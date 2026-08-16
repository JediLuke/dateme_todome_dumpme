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
end
