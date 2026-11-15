defmodule TodoMe.Core.SortTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Sort
  alias TodoMe.TestSupport.TidBitFactory

  test "priority directions always put nils last" do
    p1 = todo("p1", 1)
    p8 = todo("p8", 8)
    none = TidBitFactory.build(%{title: "none"})

    # "High first" means the MOST urgent first, and in this app a lower number
    # is more urgent — P1 is labelled "now". This assertion has now been
    # flipped twice: it originally accepted either order, then was "fixed" to
    # p8-first by reasoning from the sort mechanics instead of from what P1
    # means. If it fails, check which convention changed before touching it.
    # Nils stay last in both directions.
    assert titles(Sort.apply([none, p8, p1], :priority_high)) == ["p1", "p8", "none"]
    assert titles(Sort.apply([none, p1, p8], :priority_low)) == ["p8", "p1", "none"]
  end

  test "date sorting accepts ISO strings and leaves malformed dates last" do
    newest = TidBitFactory.build(%{title: "new", created: "2026-03-01T00:00:00Z"})
    oldest = TidBitFactory.build(%{title: "old", created: ~U[2025-01-01 00:00:00Z]})
    bad = TidBitFactory.build(%{title: "bad", created: "invalid"})

    assert titles(Sort.apply([bad, oldest, newest], :date_newest)) == ["new", "old", "bad"]
    assert titles(Sort.apply([bad, newest, oldest], :date_oldest)) == ["old", "new", "bad"]
  end

  test "title sorting is case-insensitive in both directions" do
    alpha = TidBitFactory.build(%{title: "alpha"})
    beta = TidBitFactory.build(%{title: "Beta"})
    zulu = TidBitFactory.build(%{title: "zulu"})

    assert titles(Sort.apply([zulu, beta, alpha], :title_asc)) == ["alpha", "Beta", "zulu"]
    assert titles(Sort.apply([alpha, beta, zulu], :title_desc)) == ["zulu", "Beta", "alpha"]
  end

  # QA B-227: an accented first letter sorted after "z".
  test "title sorting files an accented letter with its base letter" do
    input =
      Enum.map(
        ["Zebra crossing", "Écrire la lettre", "Öl wechseln", "apple", "eclair", "éclair", "Fix"],
        &TidBitFactory.build(%{title: &1})
      )

    assert titles(Sort.apply(input, :title_asc)) ==
             [
               "apple",
               "eclair",
               "éclair",
               "Écrire la lettre",
               "Fix",
               "Öl wechseln",
               "Zebra crossing"
             ]

    assert titles(Sort.apply(input, :title_desc)) ==
             [
               "Zebra crossing",
               "Öl wechseln",
               "Fix",
               "Écrire la lettre",
               "éclair",
               "eclair",
               "apple"
             ]

    # A title that isn't UTF-8 still sorts (by its bytes) instead of crashing.
    bad = TidBitFactory.build(%{title: <<0xFF, ?a>>})
    assert titles(Sort.apply([bad | input], :title_asc)) |> List.last() == <<0xFF, ?a>>
  end

  # QA B-277: "item 10" came before "Item 2", and "ßtraße" after "Zebra".
  test "title sorting reads a run of digits as a number and ß as ss" do
    input =
      Enum.map(
        ["item 10 boxes", "Item 2 boxes", "Zebra", "ßtraße", "Step 9", "Step 09", "#tag", "1st"],
        &TidBitFactory.build(%{title: &1})
      )

    assert titles(Sort.apply(input, :title_asc)) ==
             [
               "#tag",
               "1st",
               "Item 2 boxes",
               "item 10 boxes",
               "ßtraße",
               "Step 09",
               "Step 9",
               "Zebra"
             ]

    assert titles(Sort.apply(input, :title_desc)) |> Enum.take(4) ==
             ["Zebra", "Step 9", "Step 09", "ßtraße"]

    assert Enum.sort_by(["p10", "P2", "p1"], &Sort.text_key/1) == ["p1", "P2", "p10"]
  end

  test "due soonest orders by the action date, undated last, ties by title (Q-030)" do
    dated = fn title, meta -> TidBitFactory.build(%{title: title, meta: [meta]}) end

    overdue = dated.("overdue", %{"due_date" => "2025-12-31"})
    jan_first = dated.("jan first", %{"due_date" => "2026-01-01"})
    # Planned stands in for a missing due date, as the card's label reads it.
    planned = dated.("planned", %{"planned_date" => "2026-01-02"})
    # Due wins over planned: this one's planned day would put it first.
    due_wins = dated.("due wins", %{"due_date" => "2026-01-03", "planned_date" => "2025-01-01"})
    # A timestamp sorts by its day; on the same day, by title.
    stamped = dated.("Alpha stamped", %{"due_date" => "2026-01-03T12:00:00Z"})
    week = dated.("week plan", %{"planned_date" => %{"the_week_beginning_on" => "2026-01-04"}})
    undated_b = TidBitFactory.build(%{title: "b undated"})
    undated_a = TidBitFactory.build(%{title: "A undated"})

    input = [undated_b, week, stamped, due_wins, planned, undated_a, jan_first, overdue]

    assert titles(Sort.apply(input, :due_soonest)) == [
             "overdue",
             "jan first",
             "planned",
             "Alpha stamped",
             "due wins",
             "week plan",
             "A undated",
             "b undated"
           ]
  end

  # QA B-247: a plan for the week under way names its Sunday, a day already
  # gone, but it isn't overdue, so it must not jump the TODOs that are.
  test "due soonest keeps overdue first when this week's plan names a past Sunday" do
    today = TodoMe.Core.Clock.today()
    sunday = Date.beginning_of_week(today, :sunday)
    dated = fn title, meta -> TidBitFactory.build(%{title: title, meta: [meta]}) end

    week = dated.("this week", %{"planned_date" => %{"the_week_beginning_on" => "#{sunday}"}})
    late = dated.("overdue", %{"due_date" => "#{Date.add(today, -1)}"})
    due_today = dated.("today", %{"due_date" => "#{today}"})

    assert titles(Sort.apply([week, due_today, late], :due_soonest)) ==
             ["overdue", "this week", "today"]
  end

  test "due soonest tolerates a malformed date and a missing title" do
    bad = TidBitFactory.build(%{title: "bad", meta: [%{"due_date" => "not a day"}]})
    untitled = TidBitFactory.build(%{title: nil, meta: [%{"due_date" => "2026-02-01"}]})
    dated = TidBitFactory.build(%{title: "dated", meta: [%{"due_date" => "2026-01-01"}]})

    assert titles(Sort.apply([bad, untitled, dated], :due_soonest)) == ["dated", nil, "bad"]
  end

  # QA Q-042: a sort that answers "what next?" files finished TODOs last.
  test "priority and due sorts put done and cancelled after open ones, in the same order" do
    done1 =
      TidBitFactory.build(%{
        title: "done1",
        status: "done",
        meta: [%{"priority" => 1, "due_date" => "2026-01-01"}]
      })

    open2 =
      TidBitFactory.build(%{
        title: "open2",
        meta: [%{"priority" => 2, "due_date" => "2026-01-02"}]
      })

    gone3 =
      TidBitFactory.build(%{
        title: "gone3",
        status: "cancelled",
        meta: [%{"priority" => 3, "due_date" => "2026-01-03"}]
      })

    open5 =
      TidBitFactory.build(%{
        title: "open5",
        status: "in_progress",
        meta: [%{"priority" => 5, "due_date" => "2026-01-05"}]
      })

    bare = TidBitFactory.build(%{title: "bare"})
    all = [gone3, bare, done1, open5, open2]

    assert titles(Sort.apply(all, :priority_high)) == ["open2", "open5", "bare", "done1", "gone3"]
    assert titles(Sort.apply(all, :priority_low)) == ["open5", "open2", "bare", "gone3", "done1"]
    assert titles(Sort.apply(all, :due_soonest)) == ["open2", "open5", "bare", "done1", "gone3"]

    # Finding sorts leave them where they fall.
    assert titles(Sort.apply(all, :title_asc)) == ["bare", "done1", "gone3", "open2", "open5"]
    assert Sort.apply(all, :default) == all
  end

  defp todo(title, priority),
    do: TidBitFactory.build(%{title: title, meta: [%{"priority" => priority}]})

  defp titles(todos), do: Enum.map(todos, & &1.title)

  test "default preserves the incoming order" do
    todos = [todo("c", 3), todo("a", 1), todo("b", 2)]
    assert Sort.apply(todos, :default) == todos
  end

  test "title sorting is case-insensitive in both directions and tolerates a missing title" do
    a = TidBitFactory.build(%{title: "apple"})
    b = TidBitFactory.build(%{title: "Banana"})
    untitled = TidBitFactory.build(%{title: nil})

    assert Sort.apply([b, untitled, a], :title_asc) |> Enum.map(& &1.title) == [
             nil,
             "apple",
             "Banana"
           ]

    assert Sort.apply([a, untitled, b], :title_desc) |> Enum.map(& &1.title) == [
             "Banana",
             "apple",
             nil
           ]
  end

  test "canonical order is by creation then uuid, whatever order the memex gives (B-065)" do
    a = TidBitFactory.build(%{title: "a", created: "2026-10-01T09:00:00Z"})
    b = TidBitFactory.build(%{title: "b", created: "2026-10-02T09:00:00Z"})
    c = TidBitFactory.build(%{title: "c", created: "2026-10-02T09:00:00Z"})
    undated = TidBitFactory.build(%{title: "undated", created: nil})

    expected = [a | Enum.sort_by([b, c], & &1.uuid)] ++ [undated]

    for input <- [[undated, c, b, a], [b, a, undated, c], [a, b, c, undated]] do
      assert Sort.canonical(input) == expected
    end
  end
end
