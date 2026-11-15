defmodule TodoMe.Core.BlockersTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Blockers
  alias TodoMe.TestSupport.TidBitFactory

  # QA INBOX U-011, B-275 piece 1. A waiting TODO carries one
  # `%{uuid: blocker, kind: "blocked_by"}` link per blocker.
  defp todo(title, attrs \\ %{}) do
    attrs = Map.new(attrs)

    links =
      Enum.map(attrs[:blocked_by] || [], &%{uuid: &1.uuid, title: &1.title, kind: "blocked_by"}) ++
        (attrs[:links] || [])

    TidBitFactory.build(%{title: title, status: attrs[:status], links: links})
    |> Map.merge(Map.take(attrs, [:uuid, :deleted?]))
  end

  defp titles(todos), do: Enum.map(todos, & &1.title)

  describe "reading the links" do
    test "blocker_uuids reads blocked_by links only, oldest first, once each" do
      a = todo("a")
      b = todo("b")
      parent = todo("parent")

      waiting =
        todo("waiting",
          links: [
            %{uuid: b.uuid, kind: "blocked_by", created: "2026-10-02T09:00:00Z"},
            %{uuid: parent.uuid, kind: "subtask_of"},
            %{uuid: a.uuid, kind: "mentions"},
            %{uuid: a.uuid, kind: :blocked_by, created: "2026-10-01T09:00:00Z"},
            %{uuid: b.uuid, kind: "blocked_by", created: "2026-10-03T09:00:00Z"}
          ]
        )

      assert Blockers.blocker_uuids(waiting) == [a.uuid, b.uuid]
      assert Blockers.blocker_uuids(todo("free")) == []
      assert Blockers.blocker_uuids(%{todo("nil links") | links: nil}) == []
    end

    test "a link to itself is not a blocker" do
      me = todo("me", uuid: "me-uuid", links: [%{uuid: "me-uuid", kind: "blocked_by"}])

      assert Blockers.blocker_uuids(me) == []
      refute Blockers.waiting?([me], me)
    end

    test "blockers pairs each uuid with its TODO, or :gone when deleted or missing" do
      open = todo("open")
      done = todo("done", status: "done")
      deleted = todo("deleted", deleted?: true)
      missing = %{uuid: "no-such-uuid", title: "missing"}
      waiting = todo("waiting", blocked_by: [open, done, deleted, missing])
      all = [open, done, deleted, waiting]

      assert Blockers.blockers(all, waiting) == [
               {open.uuid, open},
               {done.uuid, done},
               {deleted.uuid, :gone},
               {"no-such-uuid", :gone}
             ]
    end
  end

  describe "waiting" do
    test "a TODO waits while one of its blockers is open" do
      todo_b = todo("todo", status: "todo")
      doing = todo("doing", status: "doing")
      blocked = todo("blocked", status: "blocked")
      no_status = todo("no status")
      waiting = todo("waiting", blocked_by: [todo_b, doing, blocked, no_status])
      all = [todo_b, doing, blocked, no_status, waiting]

      assert titles(Blockers.open_blockers(all, waiting)) == [
               "todo",
               "doing",
               "blocked",
               "no status"
             ]

      assert Blockers.waiting?(all, waiting)
    end

    test "done, cancelled, deleted and missing blockers don't count" do
      done = todo("done", status: "done")
      cancelled = todo("cancelled", status: "cancelled")
      deleted = todo("deleted", deleted?: true)
      missing = %{uuid: "no-such-uuid", title: "missing"}
      waiting = todo("waiting", blocked_by: [done, cancelled, deleted, missing])
      all = [done, cancelled, deleted, waiting]

      assert Blockers.open_blockers(all, waiting) == []
      refute Blockers.waiting?(all, waiting)
      refute Blockers.waiting?(all, todo("free"))
    end

    test "waiting never depends on the waiting TODO's own status" do
      blocker = todo("blocker")
      waiting = todo("waiting", status: "done", blocked_by: [blocker])

      assert Blockers.waiting?([blocker, waiting], waiting)
    end

    test "waiting_counts counts each live TODO's open blockers, leaving out the free ones" do
      a = todo("a")
      b = todo("b")
      done = todo("done", status: "done")
      two = todo("two", blocked_by: [a, b, done])
      one = todo("one", blocked_by: [a, done])
      none = todo("none", blocked_by: [done])
      gone = todo("gone", deleted?: true, blocked_by: [a])
      all = [a, b, done, two, one, none, gone]

      assert Blockers.waiting_counts(all) == %{two.uuid => 2, one.uuid => 1}
    end
  end

  describe "blocks" do
    test "the live TODOs that name a uuid as a blocker, in the order given" do
      blocker = todo("blocker")
      x = todo("x", blocked_by: [blocker])
      y = todo("y", status: "done", blocked_by: [blocker])
      gone = todo("gone", deleted?: true, blocked_by: [blocker])
      other = todo("other")
      all = [blocker, x, other, gone, y]

      assert titles(Blockers.blocks(all, blocker.uuid)) == ["x", "y"]
      assert Blockers.blocks(all, other.uuid) == []
    end
  end

  describe "would_loop?" do
    test "a TODO can't wait on itself" do
      a = todo("a")
      assert Blockers.would_loop?([a], a.uuid, a.uuid)
    end

    test "refuses a blocker that already waits on the TODO, at any distance" do
      a = todo("a", uuid: "a")
      b = todo("b", uuid: "b", blocked_by: [a])
      c = todo("c", uuid: "c", blocked_by: [b])
      d = todo("d", uuid: "d")
      all = [a, b, c, d]

      # b waits on a: a blocked by b would close a → b → a.
      assert Blockers.would_loop?(all, "a", "b")
      # c waits on b, which waits on a.
      assert Blockers.would_loop?(all, "a", "c")
      # The other way round is just another edge.
      refute Blockers.would_loop?(all, "c", "a")
      refute Blockers.would_loop?(all, "a", "d")
      refute Blockers.would_loop?(all, "d", "c")
    end

    test "a graph with shared blockers is not a loop" do
      a = todo("a", uuid: "a")
      b = todo("b", uuid: "b", blocked_by: [a])
      c = todo("c", uuid: "c", blocked_by: [a])
      d = todo("d", uuid: "d", blocked_by: [b, c])

      refute Blockers.would_loop?([a, b, c, d], "e", "d")
      assert Blockers.would_loop?([a, b, c, d], "a", "d")
    end

    test "a status doesn't break a loop, but a deleted TODO's links don't count" do
      a = todo("a", uuid: "a")
      b = todo("b", uuid: "b", status: "done", blocked_by: [a])
      gone = todo("gone", uuid: "gone", deleted?: true, blocked_by: [a])

      assert Blockers.would_loop?([a, b, gone], "a", "b")
      refute Blockers.would_loop?([a, b, gone], "a", "gone")
    end

    test "a loop already in stored data ends the walk" do
      x = todo("x", uuid: "x", links: [%{uuid: "y", kind: "blocked_by"}])
      y = todo("y", uuid: "y", links: [%{uuid: "x", kind: "blocked_by"}])
      a = todo("a", uuid: "a")

      refute Blockers.would_loop?([x, y, a], "a", "x")
      assert Blockers.would_loop?([x, y, a], "y", "x")
    end
  end

  describe "sibling_order" do
    test "with no links between them, siblings keep the order given" do
      [a, b, c] = for t <- ~w(a b c), do: todo(t)
      assert Blockers.sibling_order([a, b, c]) == {[a, b, c], MapSet.new()}
      assert Blockers.sibling_order([]) == {[], MapSet.new()}
    end

    test "blockers come first; the order given breaks ties" do
      c = todo("c", uuid: "c")
      a = todo("a", uuid: "a", blocked_by: [c])
      b = todo("b", uuid: "b")

      # a waits on c; b is free and older than c, so it keeps its place.
      {ordered, looped} = Blockers.sibling_order([a, b, c])
      assert titles(ordered) == ["b", "c", "a"]
      assert looped == MapSet.new()
    end

    test "a chain comes out in the order to do it" do
      d = todo("d", uuid: "d")
      c = todo("c", uuid: "c", blocked_by: [d])
      b = todo("b", uuid: "b", blocked_by: [c])
      a = todo("a", uuid: "a", blocked_by: [b])

      assert {ordered, _} = Blockers.sibling_order([a, b, c, d])
      assert titles(ordered) == ["d", "c", "b", "a"]
    end

    test "a TODO waiting on two siblings follows both" do
      a = todo("a", uuid: "a")
      b = todo("b", uuid: "b")
      w = todo("w", uuid: "w", blocked_by: [b, a])
      c = todo("c", uuid: "c")

      assert {ordered, _} = Blockers.sibling_order([w, a, c, b])
      assert titles(ordered) == ["a", "c", "b", "w"]
    end

    test "only links between the siblings move them; status doesn't" do
      outside = todo("outside", uuid: "outside")
      a = todo("a", uuid: "a", blocked_by: [outside])
      b = todo("b", uuid: "b", status: "done")
      c = todo("c", uuid: "c", blocked_by: [b])

      # a waits on a TODO elsewhere in the tree: it stays first.
      # c waits on b, done or not: b still comes before c.
      assert {ordered, _} = Blockers.sibling_order([a, c, b])
      assert titles(ordered) == ["a", "b", "c"]
    end

    test "a stored loop is broken at its oldest member, which is flagged" do
      x = todo("x", uuid: "x", links: [%{uuid: "z", kind: "blocked_by"}])
      y = todo("y", uuid: "y", links: [%{uuid: "x", kind: "blocked_by"}])
      z = todo("z", uuid: "z", links: [%{uuid: "y", kind: "blocked_by"}])
      free = todo("free", uuid: "free")
      after_loop = todo("after", uuid: "after", blocked_by: [y])

      # x → z → y → x; x is the oldest, so its wait on z is ignored and it
      # goes first, as if free; then y (on x), after (on y), z (on y).
      {ordered, looped} = Blockers.sibling_order([after_loop, x, free, y, z])
      assert titles(ordered) == ["x", "free", "y", "after", "z"]
      assert looped == MapSet.new(["x"])
    end

    test "a loop is broken at a member, never at a TODO that only waits on it" do
      waits = todo("waits", uuid: "waits", links: [%{uuid: "p", kind: "blocked_by"}])
      p = todo("p", uuid: "p", links: [%{uuid: "q", kind: "blocked_by"}])
      q = todo("q", uuid: "q", links: [%{uuid: "p", kind: "blocked_by"}])

      # p's wait on q is ignored, so p goes first; waits and q both follow it.
      {ordered, looped} = Blockers.sibling_order([waits, p, q])
      assert titles(ordered) == ["p", "waits", "q"]
      assert looped == MapSet.new(["p"])
    end

    test "two separate loops are each broken once" do
      [a, b, c, d] =
        for {t, on} <- [{"a", "b"}, {"b", "a"}, {"c", "d"}, {"d", "c"}],
            do: todo(t, uuid: t, links: [%{uuid: on, kind: "blocked_by"}])

      {ordered, looped} = Blockers.sibling_order([c, a, d, b])
      assert titles(ordered) == ["c", "a", "d", "b"]
      assert looped == MapSet.new(["c", "a"])
    end

    test "every sibling comes out once, at scale" do
      siblings =
        for i <- 1..500 do
          on = if i > 1 and rem(i, 3) != 0, do: [%{uuid: "t#{div(i, 2)}", kind: "blocked_by"}]
          todo("t#{i}", uuid: "t#{i}", links: on || [])
        end

      {ordered, looped} = Blockers.sibling_order(siblings)
      assert Enum.sort(Enum.map(ordered, & &1.uuid)) == Enum.sort(Enum.map(siblings, & &1.uuid))
      assert looped == MapSet.new()

      index = ordered |> Enum.with_index() |> Map.new(fn {t, i} -> {t.uuid, i} end)

      for t <- ordered, blocker <- Blockers.blocker_uuids(t) do
        assert index[blocker] < index[t.uuid]
      end
    end
  end

  describe "blocker_candidates (piece 3b)" do
    test "titles like the draft, never itself, a blocker it has, or a deleted TODO" do
      tap = todo("Fix the leaking tap")
      sink = todo("Fix the kitchen sink")
      gone = todo("Fix the gate", deleted?: true)
      me = todo("Fix the boiler", blocked_by: [tap])
      all = [tap, sink, gone, me]

      assert titles(Blockers.blocker_candidates(all, me.uuid, "fix")) == ["Fix the kitchen sink"]

      # Too short to match, as in "make subtask of…".
      assert Blockers.blocker_candidates(all, me.uuid, "fi") == []
    end

    # U-011: "The picker refuses a TODO that would close a loop, and the
    # status line says why". So it is listed, and the store refuses it.
    test "a TODO that would close a loop is still listed" do
      me = todo("Paint the shed")
      waiting = todo("Paint the fence", blocked_by: [me])

      assert titles(Blockers.blocker_candidates([me, waiting], me.uuid, "paint")) ==
               ["Paint the fence"]

      assert Blockers.would_loop?([me, waiting], me.uuid, waiting.uuid)
    end

    test "open TODOs come first, and the list is capped at four" do
      me = todo("Me")
      done = todo("Call the dentist", status: "done")
      open = for n <- 1..5, do: todo("Call the dentist #{n}")
      all = [me, done | open]

      found = Blockers.blocker_candidates(all, me.uuid, "call dentist")
      assert length(found) == 4
      refute "Call the dentist" in titles(found)
    end
  end
end
