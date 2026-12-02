defmodule TodoMe.GUI.Components.CalendarPaneTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Kanban
  alias TodoMe.GUI.Components.CalendarPane
  alias TodoMe.TestSupport.TidBitFactory

  setup do
    %{
      alpha: TidBitFactory.build(%{uuid: "alpha", title: "Alpha", status: "todo"}),
      beta: TidBitFactory.build(%{uuid: "beta", title: "Beta", status: "done"})
    }
  end

  test "without a search the month marks every TODO", %{alpha: alpha, beta: beta} do
    todos = %{search: "", all: [alpha, beta], board: Kanban.columns([alpha, beta])}

    assert CalendarPane.calendar_todos(todos) |> Enum.map(& &1.uuid) |> Enum.sort() == [
             "alpha",
             "beta"
           ]
  end

  # Merlinex M-397 part 2: the month follows the search as the board does.
  test "while searching the month marks only the search's matches, the board's cards",
       %{alpha: alpha, beta: beta} do
    todos = %{search: "alpha", all: [alpha, beta], board: Kanban.columns([alpha])}
    assert CalendarPane.calendar_todos(todos) |> Enum.map(& &1.uuid) == ["alpha"]
  end

  # Merlinex M-418 (F-333): a search narrows the month, it does not re-sort
  # it. The board orders each column newest first and groups by status, so
  # the matches come in `all`'s order, as with no search.
  test "a search that matches every TODO keeps the order of no search" do
    todos =
      for n <- 1..6 do
        TidBitFactory.build(%{
          uuid: "t#{n}",
          title: "Errand #{n}",
          status: Enum.at(["todo", "done", "doing"], rem(n, 3)),
          created: DateTime.add(~U[2026-12-01 10:00:00Z], n, :day)
        })
      end

    unsearched = CalendarPane.calendar_todos(%{search: "", all: todos, board: Kanban.columns(todos)})
    searched = CalendarPane.calendar_todos(%{search: "errand", all: todos, board: Kanban.columns(todos)})

    assert Enum.map(searched, & &1.uuid) == Enum.map(unsearched, & &1.uuid)
    assert Enum.map(searched, & &1.uuid) == ~w(t1 t2 t3 t4 t5 t6)
  end

  test "a search that matches some TODOs keeps their order of no search" do
    todos = for n <- 1..4, do: TidBitFactory.build(%{uuid: "t#{n}", title: "Errand #{n}", status: "todo"})
    matched = [Enum.at(todos, 3), Enum.at(todos, 1)]

    assert CalendarPane.calendar_todos(%{search: "x", all: todos, board: Kanban.columns(matched)})
           |> Enum.map(& &1.uuid) == ~w(t2 t4)
  end

  test "a search that matches nothing marks no day", %{alpha: alpha, beta: beta} do
    todos = %{search: "zzz", all: [alpha, beta], board: Kanban.columns([])}
    assert CalendarPane.calendar_todos(todos) == []
  end
end
