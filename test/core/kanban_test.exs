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

  # QA Q-038: each column follows the Sort box; Default is the board's own.
  test "each column follows the sort, and Default keeps priority then newest" do
    todos = [
      todo("b-low", "in_progress", 8),
      todo("c-high", "in_progress", 1),
      todo("a-none", "in_progress", nil)
    ]

    assert titles(Kanban.columns(todos), :in_progress) == ["c-high", "b-low", "a-none"]
    assert titles(Kanban.columns(todos, :default), :in_progress) == ["c-high", "b-low", "a-none"]

    assert titles(Kanban.columns(todos, :title_asc), :in_progress) == [
             "a-none",
             "b-low",
             "c-high"
           ]

    assert titles(Kanban.columns(todos, :title_desc), :in_progress) == [
             "c-high",
             "b-low",
             "a-none"
           ]

    assert titles(Kanban.columns(todos, :priority_low), :in_progress) == [
             "b-low",
             "c-high",
             "a-none"
           ]
  end

  test "an open TODO waiting on a blocker is drawn in Blocked instead of its column (B-275)" do
    todos = [
      todo("untriaged-waits", nil, nil),
      todo("progress-waits", "in_progress", 2),
      todo("progress-free", "in_progress", 1),
      todo("done-waits", "done", 1),
      todo("cancelled-waits", "cancelled", 1),
      todo("blocked-status", "blocked", 1)
    ]

    waiting =
      for t <- todos, String.ends_with?(t.title, "-waits"), into: %{}, do: {t.uuid, 1}

    columns = Kanban.columns(todos, :title_asc, waiting)

    assert titles(columns, :untriaged) == []
    assert titles(columns, :in_progress) == ["progress-free"]
    assert titles(columns, :blocked) == ["blocked-status", "progress-waits", "untriaged-waits"]
    # A finished TODO stays finished: Done and Cancelled keep theirs.
    assert titles(columns, :done) == ["done-waits"]
    assert titles(columns, :cancelled) == ["cancelled-waits"]
    # The status itself is never touched.
    assert Enum.find(todos, &(&1.title == "progress-waits")).status == "in_progress"
  end

  test "a legacy meta status does not move a card off untriaged" do
    # Status is canonical on the struct since the memelex column landed;
    # a leftover meta["status"] is ignored everywhere (QA B-050, Q-012).
    legacy = TidBitFactory.build(%{title: "legacy", meta: [%{"status" => "done"}]})

    contents =
      Kanban.columns([legacy])
      |> Map.new(fn {key, _title, items} -> {key, Enum.map(items, & &1.title)} end)

    assert contents.untriaged == ["legacy"]
    assert contents.done == []
  end
end
