defmodule TodoMe.GUI.Components.StatusBarCountLabelTest do
  @moduledoc """
  The search count's label when the status bar is full (T-167; shell spec §2
  item 2, §7 item 6 "Reason kept"): it drops from its floor (`"plumb…"`,
  or a query of six or fewer whole) to `"…"` only when that is what saves
  the message's end. A one-character query, as wide as `"…"`, is never
  dropped, nor any query when even `"…"` leaves the message cut.

  Each test sweeps the bar's width a pixel at a time, so it holds whatever
  the date, the counts and the font make of the room.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.StatusBar
  alias TodoMe.GUI.Theme
  alias TodoMe.TestSupport.TidBitFactory

  @title "Ring the plumber about the boiler pressure valve before the end of Friday"
  @long "plumber about the boiler pressure valve again before Friday"
  @widths 300..1200

  defp label(query, width) do
    todos = %{
      all: [TidBitFactory.build(%{uuid: "a", title: "Water the plants"})],
      match_count: 0,
      search: query,
      today: ~D[2026-11-23],
      time_zone: :system,
      last_error: nil
    }

    view = %{status_message: %{text: ~s(Created "#{@title}": hidden by the search)}}
    StatusBar.count_label(todos, view, %{size: %{width: width}})
  end

  defp text_width(text) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  defp dropped_at(query), do: Enum.filter(@widths, &(label(query, &1) == ~s(0 matching "…")))

  test "a one-character query is never dropped to \"…\", at any width" do
    assert dropped_at("q") == []
    assert label("q", 300) == ~s(0 matching "q")
  end

  test "when even \"…\" leaves the message cut, the long query keeps its floor" do
    assert label(@long, 300) == ~s(0 matching "plumb…")
  end

  test "the long query drops to \"…\" only across the widths its floor's extra room decides" do
    dropped = dropped_at(@long)
    assert dropped != [], "the drop that saves the end never happened"

    saved = text_width(~s(0 matching "plumb…")) - text_width(~s(0 matching "…"))
    assert Enum.max(dropped) - Enum.min(dropped) < saved
    assert length(dropped) == Enum.max(dropped) - Enum.min(dropped) + 1
    assert label(@long, Enum.min(dropped) - 1) == ~s(0 matching "plumb…")
  end

  test "a two-character query keeps its query unless its one cell is the difference" do
    cell = text_width("a")
    dropped = dropped_at("ab")

    assert dropped == [] or Enum.max(dropped) - Enum.min(dropped) < cell
    assert label("ab", 300) == ~s(0 matching "ab")

    unless dropped == [],
      do: assert(label("ab", Enum.min(dropped) - 1) == ~s(0 matching "ab"))
  end

  # The Board draws every TODO, not the filtered list, so it counts them
  # all; the List counts what the filter lets through (Merlinex M-473).
  test "with no query the Board counts every TODO and the List the filtered ones" do
    todos = %{
      all: [
        TidBitFactory.build(%{uuid: "a", title: "Water the plants"}),
        TidBitFactory.build(%{uuid: "b", title: "Ring the plumber"})
      ],
      match_count: 1,
      search: "",
      today: ~D[2026-11-23],
      time_zone: :system,
      last_error: nil
    }

    frame = %{size: %{width: 1200}}
    view = %{status_message: nil}

    assert StatusBar.count_label(todos, Map.put(view, :mode, :kanban), frame) == "2 TODOs"
    assert StatusBar.count_label(todos, Map.put(view, :mode, :list), frame) == "1 of 2 TODOs"

    one = %{todos | all: Enum.take(todos.all, 1)}
    assert StatusBar.count_label(one, Map.put(view, :mode, :kanban), frame) == "1 TODO"
  end
end
