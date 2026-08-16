defmodule TodoMe.Core.QueryTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Query
  alias TodoMe.TestSupport.TidBitFactory

  test "top priority orders integers, excludes unassigned and terminal statuses, and takes n" do
    p8 = todo("p8", 8)
    p1 = todo("p1", 1)
    p3 = todo("p3", 3)
    none = TidBitFactory.build(%{title: "none"})
    done = todo("done", 2, "done")
    cancelled = todo("cancelled", 2, "cancelled")

    assert Query.apply([p8, none, done, p1, cancelled, p3], {:top_priority, 2})
           |> Enum.map(& &1.title) == ["p1", "p3"]
  end

  test "needs triage treats legacy string priority as unassigned" do
    none = TidBitFactory.build(%{title: "none"})
    legacy = TidBitFactory.build(%{title: "legacy", meta: [%{"priority" => "high"}]})
    assigned = todo("assigned", 2)
    done = TidBitFactory.build(%{title: "done", status: "done"})

    assert Query.apply([none, legacy, assigned, done], :needs_triage) |> Enum.map(& &1.title) ==
             ["none", "legacy"]
  end

  test "overdue excludes done and cancelled and ignores malformed dates" do
    past = TidBitFactory.build(%{title: "past", meta: [%{"due_date" => ~D[2020-01-01]}]})
    bad = TidBitFactory.build(%{title: "bad", meta: [%{"due_date" => "wat"}]})
    done = %{past | uuid: "done", title: "done", status: "done"}

    assert Query.apply([past, bad, done], :overdue) |> Enum.map(& &1.title) == ["past"]
  end

  test "this week accepts due dates and planned week shapes inside the range" do
    today = Date.utc_today()
    %{start: start_date, end: end_date} = TodoMe.Core.Dates.week_range(today)
    due = TidBitFactory.build(%{title: "due", meta: [%{"due_date" => start_date}]})

    planned =
      TidBitFactory.build(%{
        title: "planned",
        meta: [%{"planned_date" => %{"the_week_beginning_on" => end_date}}]
      })

    outside =
      TidBitFactory.build(%{title: "outside", meta: [%{"due_date" => Date.add(end_date, 1)}]})

    assert Query.apply([outside, due, planned], :this_week) |> Enum.map(& &1.title) == [
             "due",
             "planned"
           ]
  end

  test "active and high-priority filters match Merlinex vocabulary safely" do
    pending = todo("pending", 3, "pending")
    in_progress = todo("working", 8, "in_progress")
    blocked = todo("blocked", 2, "blocked")
    low = todo("low", 13, nil)

    assert Query.apply([pending, in_progress, blocked, low], :active) |> titles() ==
             ["pending", "working", "low"]

    assert Query.apply([pending, in_progress, blocked, low], :high_priority) |> titles() ==
             ["pending", "working", "blocked"]
  end

  test "next 30 days includes today and the end date only" do
    today = Date.utc_today()
    due_today = TidBitFactory.build(%{title: "today", meta: [%{"due_date" => today}]})
    due_end = TidBitFactory.build(%{title: "end", meta: [%{"due_date" => Date.add(today, 30)}]})
    too_late = TidBitFactory.build(%{title: "late", meta: [%{"due_date" => Date.add(today, 31)}]})

    assert Query.apply([too_late, due_today, due_end], :next_30_days) |> titles() == [
             "today",
             "end"
           ]
  end

  test "search is case-insensitive across title and description" do
    title = TidBitFactory.build(%{title: "Book Dentist"})
    body = TidBitFactory.build(%{title: "Errand", data: "Pick up BLUE paint"})
    other = TidBitFactory.build(%{title: "Unrelated"})

    assert Query.search([title, body, other], "book") |> titles() == ["Book Dentist"]
    assert Query.search([title, body, other], "blue") |> titles() == ["Errand"]
    assert Query.search([title, body], "  ") == [title, body]
  end

  defp todo(title, priority, status \\ nil) do
    TidBitFactory.build(%{title: title, status: status, meta: [%{"priority" => priority}]})
  end

  defp titles(todos), do: Enum.map(todos, & &1.title)

  test "all passes everything through, done and cancelled select by canonical status" do
    open = todo("open", 1)
    done = todo("done", 1, "done")
    cancelled = todo("cancelled", 1, "cancelled")
    all = [open, done, cancelled]

    assert Query.apply(all, :all) == all
    assert Query.apply(all, :done) |> titles() == ["done"]
    assert Query.apply(all, :cancelled) |> titles() == ["cancelled"]
  end

  test "newest and oldest order by created and take n, missing dates last" do
    old = TidBitFactory.build(%{title: "old", created: ~U[2020-01-01 00:00:00Z]})
    mid = TidBitFactory.build(%{title: "mid", created: ~U[2023-01-01 00:00:00Z]})
    new = TidBitFactory.build(%{title: "new", created: ~U[2026-01-01 00:00:00Z]})
    undated = TidBitFactory.build(%{title: "undated", created: "not a date"})
    all = [mid, undated, new, old]

    assert Query.apply(all, {:newest, 2}) |> titles() == ["new", "mid"]
    assert Query.apply(all, {:oldest, 2}) |> titles() == ["old", "mid"]
    # A malformed created stamp sorts last rather than crashing the store.
    assert Query.apply(all, {:newest, 4}) |> titles() |> List.last() == "undated"
  end

  test "random takes n without repeating and tolerates asking for too many" do
    all = Enum.map(1..5, &TidBitFactory.build(%{title: "t#{&1}"}))

    picked = Query.apply(all, {:random, 3})
    assert length(picked) == 3
    assert picked |> titles() |> Enum.uniq() |> length() == 3

    assert Query.apply(all, {:random, 50}) |> length() == 5
  end

  test "this month spans the calendar month of the action date" do
    today = Date.utc_today()
    first = Date.beginning_of_month(today)
    last = Date.end_of_month(today)

    inside = due("inside", last)
    edge = due("edge", first)
    outside = due("outside", Date.add(last, 1))

    titles = Query.apply([inside, edge, outside], :this_month) |> titles()
    assert "inside" in titles
    assert "edge" in titles
    refute "outside" in titles
  end

  defp due(title, %Date{} = date) do
    TidBitFactory.build(%{title: title, meta: [%{"due_date" => date}]})
  end
end
