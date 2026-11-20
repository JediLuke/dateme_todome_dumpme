defmodule TodoMe.GUI.LatestSnapshotTest do
  @moduledoc """
  A pane takes the newest TODO snapshot waiting in its mailbox, so a burst of
  writes is drawn once instead of once per write (QA F-005, T-69).
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.LatestSnapshot

  defp snapshot(revision), do: {{Scenic.PubSub, :data}, {:radix_todos, %{revision: revision}, 0}}

  test "takes the newest queued snapshot and drops the ones before it" do
    for revision <- 2..500, do: send(self(), snapshot(revision))

    assert LatestSnapshot.latest(%{revision: 1}) == %{revision: 500}
    refute_received {{Scenic.PubSub, :data}, {:radix_todos, _, _}}
  end

  test "returns what it was given when nothing newer is queued" do
    assert LatestSnapshot.latest(%{revision: 1}) == %{revision: 1}
  end

  test "leaves every other message where it was, in order" do
    view = {{Scenic.PubSub, :data}, {:radix_todo_view, %{selected_uuid: nil}, 0}}
    send(self(), snapshot(2))
    send(self(), view)
    send(self(), :push_now)
    send(self(), snapshot(3))
    send(self(), {:edge_pull, make_ref()})

    assert LatestSnapshot.latest(%{revision: 1}) == %{revision: 3}

    assert {:messages, [^view, :push_now, {:edge_pull, _}]} =
             Process.info(self(), :messages)
  end
end
