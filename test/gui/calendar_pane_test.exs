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

  test "a search that matches nothing marks no day", %{alpha: alpha, beta: beta} do
    todos = %{search: "zzz", all: [alpha, beta], board: Kanban.columns([])}
    assert CalendarPane.calendar_todos(todos) == []
  end
end
