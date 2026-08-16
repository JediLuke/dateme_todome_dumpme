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
end
