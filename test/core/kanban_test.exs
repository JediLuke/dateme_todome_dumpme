defmodule TodoMe.Core.KanbanTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Kanban
  alias TodoMe.TestSupport.TidBitFactory

  test "returns five ordered columns and routes unknown statuses to untriaged" do
    todos = [
      todo("blocked", "blocked", 3),
      todo("done", "done", 1),
      todo("unknown", "mystery", nil),
      todo("progress-low", "in_progress", 8),
      todo("progress-high", "in_progress", 1),
      todo("cancelled", "cancelled", 2)
    ]

    columns = Kanban.columns(todos)

    assert Enum.map(columns, &elem(&1, 0)) == [
             :untriaged,
             :in_progress,
             :blocked,
             :done,
             :cancelled
           ]

    assert titles(columns, :untriaged) == ["unknown"]
    assert titles(columns, :in_progress) == ["progress-high", "progress-low"]
  end

  defp todo(title, status, priority) do
    meta = if priority, do: [%{"priority" => priority}], else: []
    TidBitFactory.build(%{title: title, status: status, meta: meta})
  end

  defp titles(columns, key) do
    {_key, _title, todos} = Enum.find(columns, &(elem(&1, 0) == key))
    Enum.map(todos, & &1.title)
  end

  test "every canonical status reaches its own column" do
    todos = [
      TidBitFactory.build(%{title: "wip", status: "in_progress"}),
      TidBitFactory.build(%{title: "stuck", status: "blocked"}),
      TidBitFactory.build(%{title: "finished", status: "done"}),
      TidBitFactory.build(%{title: "dropped", status: "cancelled"}),
      TidBitFactory.build(%{title: "new"})
    ]

    contents =
      Kanban.columns(todos)
      |> Map.new(fn {key, _title, items} -> {key, Enum.map(items, & &1.title)} end)

    assert contents == %{
             untriaged: ["new"],
             in_progress: ["wip"],
             blocked: ["stuck"],
             done: ["finished"],
             cancelled: ["dropped"]
           }
  end

  test "a legacy meta status does not move a card off untriaged" do
    # Status is canonical on the struct since the memelex column landed;
    # meta["status"] is display fallback only (Core.Colors), never routing.
    legacy = TidBitFactory.build(%{title: "legacy", meta: [%{"status" => "done"}]})

    contents =
      Kanban.columns([legacy])
      |> Map.new(fn {key, _title, items} -> {key, Enum.map(items, & &1.title)} end)

    assert contents.untriaged == ["legacy"]
    assert contents.done == []
  end
end
