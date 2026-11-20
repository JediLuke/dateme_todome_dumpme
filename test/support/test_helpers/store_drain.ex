defmodule TodoMe.TestHelpers.StoreDrain do
  @moduledoc """
  Waits for a store to work through everything already sent to it (T-68).

  A reset casts one delete per TODO and then asks the store for a snapshot.
  Each delete reloads the whole collection, so after a long list (`bulk
  300`, spex 02) the deletes take tens of seconds, and the snapshot request
  queued behind them ran out of `GenServer.call`'s 5 s default: the reset
  died although nothing was wrong.

  `await!/3` sends **one** request and waits for its reply for as long as
  the store keeps working: its reductions (the VM's count of the work a
  process has done) still rising. Its mailbox is no measure: every write
  brings back a `:refresh` from `TodoMe.Memex.EventListener`, so the queue
  can stay level while the store works flat out, and a first version that
  watched it failed a healthy reset at 31 s. A request that
  only times out leaves its message queued, so re-sending would pile up
  requests; `:gen_server.wait_response/2` waits on the same one again
  (`receive_response/2` would abandon it, and its reply never arrives).

  Only a store that does no work for `:stuck_ms` (default 30 s), or that
  has not answered after `:limit_ms` in all (default 5 min), fails, and its
  message says what was being waited for and for how long.
  """

  @stuck_ms 30_000
  @limit_ms 300_000
  @step_ms 500

  @doc """
  The store's reply to `request` (default `:sync`), once every message
  queued before it has been handled. `what` names the wait in a failure
  ("the reset's deletes").
  """
  def await!(server, what, opts \\ []) do
    stuck_ms = Keyword.get(opts, :stuck_ms, @stuck_ms)
    limit_ms = Keyword.get(opts, :limit_ms, @limit_ms)
    request = Keyword.get(opts, :request, :sync)

    pid = GenServer.whereis(server) || raise "#{inspect(server)} is not running (#{what})"
    started = now()
    req = :gen_server.send_request(pid, request)

    wait(req, pid, what, %{
      started: started,
      progress_at: started,
      reductions: reductions(pid),
      stuck_ms: stuck_ms,
      limit_ms: limit_ms
    })
  end

  defp wait(req, pid, what, acc) do
    case :gen_server.wait_response(req, min(@step_ms, acc.stuck_ms)) do
      {:reply, reply} ->
        reply

      {:error, {reason, _server}} ->
        raise "#{inspect(pid)} went down while waiting for #{what}: #{inspect(reason)}"

      :timeout ->
        t = now()
        queued = queue_len(pid)
        worked = reductions(pid)

        acc =
          if worked > acc.reductions,
            do: %{acc | progress_at: t, reductions: worked},
            else: acc

        cond do
          t - acc.progress_at >= acc.stuck_ms ->
            fail!(pid, what, acc, queued, t, "did no work for #{secs(t - acc.progress_at)}")

          t - acc.started >= acc.limit_ms ->
            fail!(pid, what, acc, queued, t, "still had not answered")

          true ->
            wait(req, pid, what, acc)
        end
    end
  end

  defp fail!(pid, what, acc, queued, t, why) do
    raise "the store (#{inspect(pid)}) #{why} while waiting for #{what}: " <>
            "#{secs(t - acc.started)} in all, #{queued} message(s) still queued"
  end

  defp queue_len(pid) do
    case Process.info(pid, :message_queue_len) do
      {:message_queue_len, n} -> n
      nil -> 0
    end
  end

  defp reductions(pid) do
    case Process.info(pid, :reductions) do
      {:reductions, n} -> n
      nil -> 0
    end
  end

  defp secs(ms), do: :erlang.float_to_binary(ms / 1000, decimals: 1) <> " s"
  defp now, do: System.monotonic_time(:millisecond)
end
