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
end
