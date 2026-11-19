defmodule TodoMe.TestHelpers.SlowestSpex do
  @moduledoc """
  An ExUnit formatter that ends a spex run by listing its slowest tests, each
  with its time and the file it is in, under the run's time limit.

  ExUnit's own `slowest:` option can't be used for this: it turns on trace
  mode, and trace mode sets every test's time limit to `:infinity`, so a spex
  that hangs would never be stopped. `scripts/run_spex.sh` adds this beside
  `ExUnit.CLIFormatter`; `SPEX_SLOWEST` is how many it lists (default 15,
  0 for none). Each `spex` block is one ExUnit test (T-66).
  """
  use GenServer

  @impl true
  def init(opts) do
    count =
      case Integer.parse(System.get_env("SPEX_SLOWEST", "15")) do
        {n, ""} when n >= 0 -> n
        _ -> 15
      end

    {:ok, %{count: count, timeout: opts[:timeout], tests: []}}
  end

  @impl true
  def handle_cast({:test_finished, %ExUnit.Test{} = test}, state) do
    {:noreply, %{state | tests: [test | state.tests]}}
  end

  def handle_cast({:suite_finished, _times_us}, %{count: count} = state) when count > 0 do
    slowest = state.tests |> Enum.sort_by(&elapsed/1, :desc) |> Enum.take(count)
    IO.puts(["\n", heading(length(slowest), state.timeout) | Enum.map(slowest, &line/1)])
    {:noreply, state}
  end

  def handle_cast(_event, state), do: {:noreply, state}

  defp heading(n, timeout), do: "Slowest #{n} spex tests (time limit #{limit(timeout)}):\n"

  defp limit(ms) when is_integer(ms), do: seconds(ms * 1000)
  defp limit(other), do: inspect(other)

  # ExUnit records a test it stopped at its limit as taking no time at all, so
  # such a test is listed at its limit, first, and marked.
  defp elapsed(%ExUnit.Test{} = test) do
    case timed_out(test) do
      nil -> test.time
      ms -> ms * 1000
    end
  end

  defp timed_out(%ExUnit.Test{state: {:failed, failures}}) do
    Enum.find_value(failures, fn
      {:error, %ExUnit.TimeoutError{timeout: ms}, _stack} -> ms
      _ -> nil
    end)
  end

  defp timed_out(_test), do: nil

  defp line(%ExUnit.Test{} = test) do
    file = Path.relative_to_cwd(test.tags[:file] || "?")

    status =
      cond do
        timed_out(test) -> " TIMED OUT"
        test.state -> " FAILED"
        true -> ""
      end

    "  #{String.pad_leading(seconds(elapsed(test)), 7)}  #{file}:#{test.tags[:line]}  #{test.name}#{status}\n"
  end

  defp seconds(us), do: :erlang.float_to_binary(us / 1_000_000, decimals: 1) <> " s"
end
