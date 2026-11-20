defmodule TodoMe.TestHelpers.StoreDrainTest do
  @moduledoc """
  T-68: a reset waits for the store's queued deletes however long they take,
  and fails, saying what it waited for, only when the store is really stuck.
  """
  use ExUnit.Case, async: true

  alias TodoMe.TestHelpers.StoreDrain

  # A store whose every cast takes `ms` to handle, as a delete with its
  # whole-collection reload does on a big memex.
  defmodule SlowStore do
    use GenServer

    def init(ms), do: {:ok, %{ms: ms, handled: 0}}

    def handle_cast(:work, state) do
      Process.sleep(state.ms)
      {:noreply, bump(state)}
    end

    def handle_cast(:hang, _state) do
      Process.sleep(:infinity)
    end

    def handle_call(:sync, _from, state), do: {:reply, state.handled, state}
    defp bump(state), do: %{state | handled: state.handled + 1}
  end

  test "waits past GenServer's 5 s default while the queue keeps shrinking" do
    {:ok, store} = GenServer.start_link(SlowStore, 120)
    for _ <- 1..55, do: GenServer.cast(store, :work)

    # What the reset did before T-68: the snapshot request ran out.
    assert catch_exit(GenServer.call(store, :sync)) |> elem(0) == :timeout

    assert StoreDrain.await!(store, "the deletes") >= 55
    # One request, not one per wait step: nothing of ours is left queued.
    assert Process.info(store, :message_queue_len) == {:message_queue_len, 0}
  end

  test "a store that handles nothing fails, naming the wait and how long" do
    {:ok, store} = GenServer.start(SlowStore, 10)
    GenServer.cast(store, :hang)
    for _ <- 1..3, do: GenServer.cast(store, :work)

    error =
      assert_raise RuntimeError, fn ->
        StoreDrain.await!(store, "the reset's deletes", stuck_ms: 1_000)
      end

    assert error.message =~ "handled nothing for 1."
    assert error.message =~ "while waiting for the reset's deletes"
    assert error.message =~ ~r/\d+\.\d s in all, 4 message\(s\) still queued/
  end

  test "a store that keeps moving but never answers fails at the overall limit" do
    {:ok, store} = GenServer.start_link(SlowStore, 200)
    for _ <- 1..50, do: GenServer.cast(store, :work)

    error =
      assert_raise RuntimeError, fn ->
        StoreDrain.await!(store, "the seeds", stuck_ms: 1_000, limit_ms: 1_500)
      end

    assert error.message =~ "still had not answered while waiting for the seeds"
  end

  test "a store that is not running says so" do
    assert_raise RuntimeError, ~r/is not running \(the seeds\)/, fn ->
      StoreDrain.await!(:no_such_store_t68, "the seeds")
    end
  end
end
