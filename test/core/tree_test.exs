defmodule TodoMe.Core.TreeTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.{Sort, Tree}
  alias TodoMe.TestSupport.TidBitFactory

  # QA B-165 piece 1 (INBOX U-010): the list as a tree of subtasks.

  defp todo(title, minute, attrs \\ %{}) do
    links = if attrs[:parent], do: [%{uuid: attrs[:parent], kind: "subtask_of"}], else: []

    links =
      links ++ for on <- List.wrap(attrs[:waits_on]), do: %{uuid: uuid(on), kind: "blocked_by"}

    meta = for priority <- List.wrap(attrs[:priority]), do: %{"priority" => priority}

    %{
      uuid: "uuid-" <> title,
      title: title,
      created: %{~U[2026-10-01 09:00:00Z] | minute: minute},
      links: links,
      meta: meta,
      deleted?: Map.get(attrs, :deleted?, false)
    }
    |> Map.merge(Map.take(attrs, [:status]))
    |> TidBitFactory.build()
  end

  defp uuid(title), do: "uuid-" <> title

  # {title, depth, caret}, with "↻" before a loop leaf and "~" before a
  # context row, so a whole tree reads as one list.
  defp shape(rows) do
    Enum.map(rows, fn row ->
      "uuid-" <> title = row.uuid
      mark = if(row.loop?, do: "↻", else: "") <> if(row.context?, do: "~", else: "")
      {mark <> title, row.depth, row.caret}
    end)
  end

  defp family do
    parent = todo("parent", 0)
    # Created out of list order: children come in creation order.
    b = todo("b", 5, %{parent: uuid("parent")})
    a = todo("a", 2, %{parent: uuid("parent")})
    leaf = todo("leaf", 6, %{parent: uuid("a")})
    other = todo("other", 1)
    [parent, b, a, leaf, other]
  end

  test "a list without subtasks is the matches, in order, flat" do
    all = [todo("x", 0), todo("y", 1), todo("z", 2)]
    rows = Tree.rows(all, Enum.reverse(all), MapSet.new())

    assert shape(rows) == [{"z", 0, :none}, {"y", 0, :none}, {"x", 0, :none}]
    assert Enum.all?(rows, &(&1.hidden == 0 and &1.more_levels == 0))
  end

  test "collapsed to start: a parent shows a caret and hides its children" do
    all = family()

    assert shape(Tree.rows(all, all, MapSet.new())) == [
             {"parent", 0, :collapsed},
             {"other", 0, :none}
           ]
  end

  test "expanded: children indented under the parent, in creation order" do
    all = family()

    assert shape(Tree.rows(all, all, [uuid("parent")])) == [
             {"parent", 0, :expanded},
             {"a", 1, :collapsed},
             {"b", 1, :none},
             {"other", 0, :none}
           ]
  end

  test "nested: a child with children has its own caret, one more indent" do
    all = family()

    assert shape(Tree.rows(all, all, [uuid("parent"), uuid("a")])) == [
             {"parent", 0, :expanded},
             {"a", 1, :expanded},
             {"leaf", 2, :none},
             {"b", 1, :none},
             {"other", 0, :none}
           ]

    # A child expanded under a collapsed parent stays out of sight.
    assert shape(Tree.rows(all, all, [uuid("a")])) == [
             {"parent", 0, :collapsed},
             {"other", 0, :none}
           ]
  end

  test "a filter matching only a child draws it under its dimmed parent, counting the hidden" do
    all = family()
    [_parent, b | _] = all
    rows = Tree.rows(all, [b], MapSet.new())

    assert shape(rows) == [{"~parent", 0, :expanded}, {"b", 1, :none}]
    assert Enum.map(rows, & &1.hidden) == [1, 0]
  end

  test "a match deep down opens every ancestor down to it" do
    all = family()
    leaf = Enum.find(all, &(&1.title == "leaf"))
    rows = Tree.rows(all, [leaf], MapSet.new())

    assert shape(rows) == [{"~parent", 0, :expanded}, {"~a", 1, :expanded}, {"leaf", 2, :none}]
    # parent hides b; a hides nothing.
    assert Enum.map(rows, & &1.hidden) == [1, 0, 0]
  end

  test "a matching parent keeps its caret; its unmatched children are counted" do
    all = family()
    [parent, b, _a, _leaf, other] = all

    rows = Tree.rows(all, [parent, b, other], [uuid("parent")])
    assert shape(rows) == [{"parent", 0, :expanded}, {"b", 1, :none}, {"other", 0, :none}]
    assert hd(rows).hidden == 1

    assert shape(Tree.rows(all, [parent, b, other], MapSet.new())) == [
             {"parent", 0, :collapsed},
             {"other", 0, :none}
           ]
  end

  # Q-036 (B-165 piece 3b): while the search box has text, a matching
  # parent opens down to its matching subtasks; filters keep the carets.
  test "searching opens a matching parent down to its matching subtasks, counting the rest" do
    all = family()
    [parent, b, _a, leaf, other] = all

    rows = Tree.rows(all, [parent, b, other], MapSet.new(), open_matches: true)
    assert shape(rows) == [{"parent", 0, :expanded}, {"b", 1, :none}, {"other", 0, :none}]
    assert hd(rows).hidden == 1

    # Deeper: the path down to the match opens too, the parent still a match.
    rows = Tree.rows(all, [parent, leaf], MapSet.new(), open_matches: true)
    assert shape(rows) == [{"parent", 0, :expanded}, {"~a", 1, :expanded}, {"leaf", 2, :none}]
    assert Enum.map(rows, & &1.hidden) == [1, 0, 0]
  end

  test "searching, a parent the user opened shows every subtask, the misses dimmed" do
    all = family()
    [parent, b, _a, leaf, other] = all

    rows = Tree.rows(all, [parent, b, other], [uuid("parent")], open_matches: true)

    assert shape(rows) == [
             {"parent", 0, :expanded},
             {"~a", 1, :collapsed},
             {"b", 1, :none},
             {"other", 0, :none}
           ]

    assert hd(rows).hidden == 0

    # A dimmed ancestor the user opened shows its other subtasks as well.
    rows = Tree.rows(all, [leaf], [uuid("parent")], open_matches: true)

    assert shape(rows) == [
             {"~parent", 0, :expanded},
             {"~a", 1, :expanded},
             {"leaf", 2, :none},
             {"~b", 1, :none}
           ]

    assert hd(rows).hidden == 0
  end

  test "searching, a matching parent whose subtasks all miss keeps its caret" do
    all = family()
    [parent, _b, _a, _leaf, other] = all

    assert shape(Tree.rows(all, [parent, other], MapSet.new(), open_matches: true)) == [
             {"parent", 0, :collapsed},
             {"other", 0, :none}
           ]

    # Pressing it shows them all.
    assert shape(Tree.rows(all, [parent, other], [uuid("parent")], open_matches: true)) == [
             {"parent", 0, :expanded},
             {"~a", 1, :collapsed},
             {"~b", 1, :none},
             {"other", 0, :none}
           ]

    # A filter that leaves every subtask out still draws no caret.
    assert shape(Tree.rows(all, [parent, other], MapSet.new())) == [
             {"parent", 0, :none},
             {"other", 0, :none}
           ]
  end

  test "the sort orders top-level rows; a child sorted early doesn't move its parent" do
    all = family()
    [parent, b, a, leaf, other] = all

    # Sorted with the children first and the parent last.
    assert shape(Tree.rows(all, [b, a, leaf, other, parent], MapSet.new())) == [
             {"other", 0, :none},
             {"parent", 0, :collapsed}
           ]

    # A context row takes the place of its first match.
    assert shape(Tree.rows(all, [b, other], MapSet.new())) |> Enum.map(&elem(&1, 0)) ==
             ["~parent", "b", "other"]

    assert shape(Tree.rows(all, [other, b], MapSet.new())) |> Enum.map(&elem(&1, 0)) ==
             ["other", "~parent", "b"]
  end

  # QA Q-041: siblings follow the chosen sort, each level on its own, and
  # creation order breaks a tie; a parent's place is its own, never its
  # children's.
  test "subtasks follow the chosen sort, each level on its own" do
    all = family()
    open = [uuid("parent"), uuid("a")]

    assert shape(Tree.rows(all, Sort.apply(all, :title_desc), open, sort: :title_desc)) == [
             {"parent", 0, :expanded},
             {"b", 1, :none},
             {"a", 1, :expanded},
             {"leaf", 2, :none},
             {"other", 0, :none}
           ]

    # Default is creation order, at every level.
    assert shape(Tree.rows(all, all, open, sort: :default)) ==
             shape(Tree.rows(all, all, open))
  end

  test "under Priority a P1 subtask is above a P13 one, ties in creation order, done last" do
    parent = todo("parent", 0)
    low = todo("low", 1, %{parent: uuid("parent"), priority: 13})
    tie_old = todo("tie-old", 2, %{parent: uuid("parent"), priority: 5})
    done = todo("done", 3, %{parent: uuid("parent"), priority: 1, status: "done"})
    tie_new = todo("tie-new", 4, %{parent: uuid("parent"), priority: 5})
    urgent = todo("urgent", 5, %{parent: uuid("parent"), priority: 1})
    unset = todo("unset", 6, %{parent: uuid("parent")})
    all = [parent, low, tie_old, done, tie_new, urgent, unset]

    rows = Tree.rows(all, Sort.apply(all, :priority_high), [uuid("parent")], sort: :priority_high)

    assert Enum.map(shape(rows), &elem(&1, 0)) ==
             ~w(parent urgent tie-old tie-new low unset done)

    # A search opens the parent down to its matches in the same order.
    matches = [urgent, low, tie_new]
    searched = Tree.rows(all, matches, MapSet.new(), open_matches: true, sort: :priority_high)

    assert Enum.map(shape(searched), &elem(&1, 0)) == ~w(~parent urgent tie-new low)
  end

  # QA B-275 piece 5 (INBOX U-011): under Default, siblings at every level
  # come in the order they can be done, each after the siblings it waits on,
  # the order given breaking a tie (Q-048).
  test "under Default a top-level TODO comes after the top-level TODOs it waits on" do
    a = todo("a", 0, %{waits_on: "c"})
    b = todo("b", 1)
    c = todo("c", 2)
    all = [a, b, c]

    assert Enum.map(shape(Tree.rows(all, all, MapSet.new())), &elem(&1, 0)) == ~w(b c a)

    assert Enum.map(shape(Tree.rows(all, all, MapSet.new(), sort: :default)), &elem(&1, 0)) ==
             ~w(b c a)

    # Another sort ignores the links.
    sorted = Tree.rows(all, Sort.apply(all, :title_asc), MapSet.new(), sort: :title_asc)
    assert Enum.map(shape(sorted), &elem(&1, 0)) == ~w(a b c)
  end

  test "under Default subtasks come after the siblings they wait on; other links don't move them" do
    parent = todo("parent", 0)
    x = todo("x", 1, %{parent: uuid("parent"), waits_on: "z"})
    y = todo("y", 2, %{parent: uuid("parent"), waits_on: "other"})
    z = todo("z", 3, %{parent: uuid("parent")})
    other = todo("other", 4)
    all = [parent, x, y, z, other]

    rows = Tree.rows(all, all, [uuid("parent")], sort: :default)
    assert Enum.map(shape(rows), &elem(&1, 0)) == ~w(parent y z x other)
  end

  test "under Default a filter's own order breaks ties, and a context row keeps its place" do
    a = todo("a", 0, %{waits_on: "c"})
    b = todo("b", 1)
    c = todo("c", 2)
    parent = todo("parent", 3)
    kid = todo("kid", 4, %{parent: uuid("parent")})
    all = [a, b, c, parent, kid]

    # A filter like Top priority hands the matches over in its own order.
    rows = Tree.rows(all, [b, a, kid, c], MapSet.new(), sort: :default)
    assert Enum.map(shape(rows), &elem(&1, 0)) == ~w(b c ~parent kid a)
  end

  # QA B-322: a search or filter that hides the middle of a chain of waits
  # must not let the end of the chain jump above its start.
  test "under Default a wait through a hidden top-level TODO still orders the matches" do
    a = todo("a", 0, %{waits_on: "b"})
    b = todo("b", 1, %{waits_on: "c"})
    c = todo("c", 2)
    all = [a, b, c]

    assert Enum.map(shape(Tree.rows(all, all, MapSet.new())), &elem(&1, 0)) == ~w(c b a)
    assert Enum.map(shape(Tree.rows(all, [a, c], MapSet.new())), &elem(&1, 0)) == ~w(c a)

    # A loop is broken where the whole list breaks it (at a, hidden here),
    # so the matches keep the unfiltered order and carry no ↻ of their own.
    x = todo("x", 3, %{waits_on: "y"})
    y = todo("y", 4, %{waits_on: "z"})
    z = todo("z", 5, %{waits_on: "x"})
    loop = [x, y, z]
    assert Enum.map(shape(Tree.rows(loop, loop, MapSet.new())), &elem(&1, 0)) == ~w(x z y)
    rows = Tree.rows(loop, [y, z], MapSet.new())
    assert Enum.map(shape(rows), &elem(&1, 0)) == ~w(z y)
    refute Enum.any?(rows, & &1.wait_loop?)
  end

  test "under Default a loop of waits draws every TODO once" do
    a = todo("a", 0, %{waits_on: "b"})
    b = todo("b", 1, %{waits_on: "a"})
    c = todo("c", 2)
    all = [a, b, c]

    # Broken at its oldest member, a, whose wait is ignored.
    assert Enum.map(shape(Tree.rows(all, all, MapSet.new())), &elem(&1, 0)) == ~w(a b c)
  end

  # B-275 piece 5b: the member whose waits were ignored is marked (the ↻).
  test "under Default the TODO a loop of waits is broken at is marked, at every level" do
    a = todo("a", 0, %{waits_on: "b"})
    b = todo("b", 1, %{waits_on: "a"})
    c = todo("c", 2, %{waits_on: "a"})
    parent = todo("parent", 3)
    x = todo("x", 4, %{parent: uuid("parent"), waits_on: "y"})
    y = todo("y", 5, %{parent: uuid("parent"), waits_on: "x"})
    all = [a, b, c, parent, x, y]

    marked = fn rows -> for %{wait_loop?: true} = row <- rows, do: row.uuid end

    rows = Tree.rows(all, all, [uuid("parent")])
    assert marked.(rows) == [uuid("a"), uuid("x")]
    assert Enum.all?(rows, &is_boolean(&1.wait_loop?))

    # Another sort doesn't use the links, so nothing was broken.
    sorted = Tree.rows(all, Sort.apply(all, :title_asc), [uuid("parent")], sort: :title_asc)
    assert marked.(sorted) == []
  end

  test "a child whose parent is deleted or missing is top-level" do
    gone = todo("gone", 0, %{deleted?: true})
    orphan = todo("orphan", 1, %{parent: uuid("gone")})
    stray = todo("stray", 2, %{parent: uuid("never-existed")})
    all = [gone, orphan, stray]

    assert shape(Tree.rows(all, [orphan, stray], [uuid("gone")])) == [
             {"orphan", 0, :none},
             {"stray", 0, :none}
           ]
  end

  defp loop_rows(rows), do: Enum.filter(rows, & &1.loop?)

  test "a two-TODO loop: the oldest is top-level, drawn once, then one ↻ leaf" do
    a = todo("a", 1, %{parent: uuid("b")})
    b = todo("b", 2, %{parent: uuid("a")})
    all = [b, a]

    assert shape(Tree.rows(all, all, MapSet.new())) == [{"a", 0, :collapsed}]

    rows = Tree.rows(all, all, [uuid("a"), uuid("b")])
    assert shape(rows) == [{"a", 0, :expanded}, {"b", 1, :expanded}, {"↻a", 2, :none}]
    assert length(loop_rows(rows)) == 1
  end

  test "a three-TODO loop draws each member once and one ↻ leaf" do
    a = todo("a", 3, %{parent: uuid("c")})
    b = todo("b", 1, %{parent: uuid("a")})
    c = todo("c", 2, %{parent: uuid("b")})
    all = [a, b, c]

    rows = Tree.rows(all, all, [uuid("a"), uuid("b"), uuid("c")])
    # b's child is c (c's parent is b), c's is a, and a's closes the loop.
    assert shape(rows) == [
             {"b", 0, :expanded},
             {"c", 1, :expanded},
             {"a", 2, :expanded},
             {"↻b", 3, :none}
           ]

    assert length(loop_rows(rows)) == 1
  end

  test "a TODO hanging off a loop is reached under it" do
    a = todo("a", 1, %{parent: uuid("b")})
    b = todo("b", 2, %{parent: uuid("a")})
    hang = todo("hang", 3, %{parent: uuid("b")})
    all = [a, b, hang]

    rows = Tree.rows(all, all, [uuid("a"), uuid("b")])

    assert shape(rows) == [
             {"a", 0, :expanded},
             {"b", 1, :expanded},
             {"↻a", 2, :none},
             {"hang", 2, :none}
           ]

    assert length(loop_rows(rows)) == 1

    # Searched for alone, it is drawn under the loop's dimmed members.
    assert shape(Tree.rows(all, [hang], MapSet.new())) == [
             {"~a", 0, :expanded},
             {"~b", 1, :expanded},
             {"↻a", 2, :none},
             {"hang", 2, :none}
           ]
  end

  test "a TODO that names itself as parent is one row and its ↻ leaf" do
    own = todo("self", 0, %{parent: uuid("self")})

    assert shape(Tree.rows([own], [own], [uuid("self")])) == [
             {"self", 0, :expanded},
             {"↻self", 1, :none}
           ]
  end

  test "an 11-deep chain stops at 10 levels with a more-levels note" do
    chain =
      for n <- 1..11 do
        parent = if n > 1, do: %{parent: uuid("t#{n - 1}")}, else: %{}
        todo("t#{n}", n, parent)
      end

    rows = Tree.rows(chain, chain, Enum.map(chain, & &1.uuid))

    assert length(rows) == 10
    assert Enum.map(rows, & &1.depth) == Enum.to_list(0..9)
    last = List.last(rows)
    assert last.uuid == uuid("t10")
    assert last.caret == :none
    assert last.more_levels == 1
    assert Enum.all?(Enum.drop(rows, -1), &(&1.more_levels == 0))
    assert Tree.max_levels() == 10
  end
end
