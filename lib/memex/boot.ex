defmodule TodoMe.Memex.Boot do
  @moduledoc "Prepares, boots, and waits for TodoMe's configured memex."

  @poll_interval_ms 250

  def start! do
    environment =
      Application.get_env(:memelex, :environment) ||
        raise "missing :memelex, :environment configuration"

    memex_directory =
      Map.get(environment, :memex_directory) ||
        raise "missing :memex, :environment memex_directory configuration"

    File.mkdir_p!(memex_directory)
    Application.put_env(:memelex, :started_by_flamelex?, true)

    # TodoMe reads TidBits; it does not run agents. Left on, loading an
    # environment compiles every `.ex` under `<memex>/agents` before the wiki
    # opens and then starts a process per active agent — 25.8 seconds of the
    # 26-second boot on the JediLuke memex, against 4ms to open wiki.db.
    # Nothing is lost: `Memelex.My.Agents.boot/1` still compiles and boots an
    # agent on demand if a host ever asks for one.
    Application.put_env(:memelex, :boot_agents?, false)

    {:ok, _started_apps} = Application.ensure_all_started(:memelex)

    # The pinned Memelex BootLoader currently only auto-loads ~/.memex; its
    # config-environment branch is still a TODO. Load the configured environment
    # explicitly unless another environment already made the wiki available.
    unless Memelex.My.Wiki.available?() do
      environment
      |> Memelex.new_environment()
      |> Memelex.load_env()
    end

    :ok
  end

  @doc """
  The directory of the memex open now, or nil when none is (closed, or between
  a host's close and its next load). The store reads this when told the memex
  changed, so it follows what is open, whatever order the events came in.
  """
  def open_directory do
    case Memelex.current_environment() do
      %{memex_directory: directory} -> directory
      nil -> nil
    end
  end

  def ready? do
    if Memelex.My.Wiki.available?() do
      case Ecto.Adapters.SQL.query(
             Memelex.Repo,
             "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'tidbits'",
             []
           ) do
        {:ok, %{rows: [["tidbits"]]}} -> true
        {:error, _reason} -> false
        _not_migrated_yet -> false
      end
    else
      false
    end
  rescue
    _exception -> false
  catch
    _kind, _reason -> false
  end

  def await_ready!(timeout_ms \\ 30_000)

  def await_ready!(timeout_ms) when is_integer(timeout_ms) and timeout_ms >= 0 do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    await_ready_until!(deadline, timeout_ms)
  end

  defp await_ready_until!(deadline, timeout_ms) do
    if ready?() do
      :ok
    else
      if System.monotonic_time(:millisecond) >= deadline do
        raise "memelex did not become ready within #{timeout_ms}ms"
      end

      Process.sleep(@poll_interval_ms)
      await_ready_until!(deadline, timeout_ms)
    end
  end
end
