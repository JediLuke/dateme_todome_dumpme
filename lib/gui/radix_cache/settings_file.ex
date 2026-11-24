defmodule TodoMe.RadixCache.SettingsFile do
  @moduledoc """
  The saved defaults: the settings TodoMe starts with.

  A setting saves itself: picking a time zone or a theme mode (night, day;
  T-53) applies it and writes it here at once (Luke, Q-111 B a; shell spec
  §2, T-96). There is no "Save Settings as Default" any more; it was
  Quillex's contract, and a picked zone was lost at restart unless that item
  was found too. Read on boot, written on every
  change.

  Lives at `~/.config/todome/settings.json` (or under `$XDG_CONFIG_HOME`);
  the test config points it somewhere disposable so a spex can never rewrite
  a person's defaults.
  """

  require Logger

  alias TodoMe.Core.Clock

  # Only these. A key added to a snapshot does not become a saved setting by
  # accident — it has to be named here, so what persists stays a decision.
  @persisted [:time_zone, :theme]

  @themes %{"night" => :night, "day" => :day}

  @doc "The settings file's path, whether or not it exists."
  def path do
    Application.get_env(:todo_me, :settings_path) ||
      Path.join([config_dir(), "todome", "settings.json"])
  end

  @doc "Which settings are saved."
  def persisted_keys, do: @persisted

  @doc """
  The saved settings, or an empty map when there are none.

  The file is outside the program and a person may well have edited it, so
  a missing, unreadable or malformed file means "no saved settings" rather
  than a crash, and an unknown key or value is dropped rather than trusted.
  """
  def load do
    with {:ok, body} <- File.read(path()),
         {:ok, raw} when is_map(raw) <- Jason.decode(body) do
      decode(raw)
    else
      {:error, :enoent} ->
        %{}

      other ->
        Logger.warning("Ignoring #{path()}: #{inspect(other)}")
        %{}
    end
  end

  @doc "Writes `settings` as the defaults. `{:ok, path}` or `{:error, reason}`."
  def save(settings) when is_map(settings) do
    body =
      settings
      |> Map.take(@persisted)
      |> encode()
      |> Jason.encode!(pretty: true)

    file = path()

    # Written beside it and renamed over it, so a reader never sees half a
    # file, and two writers never interleave into one.
    temp = "#{file}.#{System.unique_integer([:positive])}.tmp"

    with :ok <- File.mkdir_p(Path.dirname(file)),
         :ok <- File.write(temp, body <> "\n"),
         :ok <- File.rename(temp, file) do
      {:ok, file}
    else
      error ->
        File.rm(temp)
        error
    end
  end

  @doc """
  Saves `changes` over the saved settings, keeping every other one: saving
  the zone must not drop the saved theme, nor the other way round.
  `{:ok, path}` or `{:error, reason}`.
  """
  def update(changes) when is_map(changes) do
    # Two stores save (TodoStore the zone, ViewStore the theme), and the
    # spex reset sets both at once: the load, merge and save run one at a
    # time, or one store's key is lost to the other's stale load.
    :global.trans({__MODULE__, self()}, fn -> load() |> Map.merge(changes) |> save() end, [node()])
  end

  defp encode(settings) do
    Map.new(settings, fn
      {:time_zone, :system} -> {:time_zone, "system"}
      {:theme, mode} -> {:theme, Atom.to_string(mode)}
      other -> other
    end)
  end

  defp decode(raw) do
    Enum.reduce(raw, %{}, fn
      {"time_zone", "system"}, acc ->
        Map.put(acc, :time_zone, :system)

      {"time_zone", zone}, acc ->
        if Clock.valid?(zone), do: Map.put(acc, :time_zone, zone), else: acc

      {"theme", mode}, acc when is_map_key(@themes, mode) ->
        Map.put(acc, :theme, Map.fetch!(@themes, mode))

      _unknown, acc ->
        acc
    end)
  end

  defp config_dir do
    System.get_env("XDG_CONFIG_HOME") || Path.join(System.user_home!(), ".config")
  end
end
