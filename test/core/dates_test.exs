defmodule TodoMe.Core.DatesTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Dates
  alias TodoMe.TestSupport.TidBitFactory

  test "parses supported values and turns malformed values into nil" do
    assert Dates.parse(~D[2026-01-02]) == ~D[2026-01-02]
    assert Dates.parse("2026-01-02") == ~D[2026-01-02]
    assert %DateTime{} = Dates.parse("2026-01-02T03:04:05Z")
    assert Dates.parse("not-a-date") == nil
    assert Dates.parse(123) == nil
  end

  test "uses Sunday-based week ranges" do
    assert Dates.week_range(~D[2026-01-14]) == %{start: ~D[2026-01-11], end: ~D[2026-01-17]}
  end

  test "reads due and planned dates safely including planned week maps" do
    due = TidBitFactory.build(%{meta: [%{"due_date" => "2026-01-02"}]})

    planned =
      TidBitFactory.build(%{
        meta: [%{"planned_date" => %{"the_week_beginning_on" => "2026-01-04"}}]
      })

    malformed = TidBitFactory.build(%{meta: [%{"due_date" => "bad"}]})

    assert Dates.due_date(due) == ~D[2026-01-02]
    assert Dates.planned_date(planned) == ~D[2026-01-04]
    assert Dates.due_date(malformed) == nil
    refute Dates.overdue?(malformed, ~D[2026-01-10])
  end

  test "planned weeks are overdue relative to this week's Sunday" do
    old =
      TidBitFactory.build(%{
        meta: [%{"planned_date" => %{"the_week_beginning_on" => ~D[2026-01-04]}}]
      })

    refute Dates.overdue?(old, ~D[2026-01-10])
    assert Dates.overdue?(old, ~D[2026-01-11])
  end

  # QA B-080 (Q-013): the words a card and the details pane put on a date.
  describe "cue/3" do
    @today ~D[2026-10-13]

    defp dated(meta), do: TidBitFactory.build(%{meta: [meta]})

    test "a due date says overdue before today, today on the day, due after" do
      assert Dates.cue(dated(%{"due_date" => "2026-10-10"}), true, @today) ==
               {:overdue, "overdue 2026-10-10"}

      assert Dates.cue(dated(%{"due_date" => "2026-10-13"}), true, @today) ==
               {:today, "due today"}

      assert Dates.cue(dated(%{"due_date" => "2026-10-18"}), true, @today) ==
               {:due, "due 2026-10-18"}
    end

    test "a finished TODO is never overdue or due today" do
      assert Dates.cue(dated(%{"due_date" => "2026-10-10"}), false, @today) ==
               {:due, "due 2026-10-10"}

      assert Dates.cue(dated(%{"due_date" => "2026-10-13"}), false, @today) ==
               {:due, "due 2026-10-13"}
    end

    test "a planned day, and a planned week read as that week" do
      assert Dates.cue(dated(%{"planned_date" => "2026-10-14"}), true, @today) ==
               {:planned, "planned 2026-10-14"}

      week = dated(%{"planned_date" => %{"the_week_beginning_on" => "2026-10-11"}})
      assert Dates.cue(week, true, @today) == {:planned, "planned week of 2026-10-11"}

      last_week = dated(%{"planned_date" => %{"the_week_beginning_on" => "2026-10-04"}})
      assert Dates.cue(last_week, true, @today) == {:overdue, "overdue week of 2026-10-04"}
    end

    test "the due date wins over a plan, and no date is no cue" do
      both = dated(%{"due_date" => "2026-10-13", "planned_date" => "2026-10-01"})
      assert Dates.cue(both, true, @today) == {:today, "due today"}
      assert Dates.cue(dated(%{}), true, @today) == nil
    end

    test "planned_label/1 names a week plan as the week" do
      week = dated(%{"planned_date" => %{"the_week_beginning_on" => ~D[2026-10-11]}})
      assert Dates.planned_label(week) == "week of 2026-10-11"
      assert Dates.planned_label(dated(%{"planned_date" => "2026-10-14"})) == "2026-10-14"
      assert Dates.planned_label(dated(%{})) == nil
    end
  end
end
