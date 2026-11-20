defmodule TodoMe.Core.SubtasksTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Subtasks
  alias TodoMe.TestSupport.TidBitFactory

  # A subtask is its `subtask_of` link; `legacy:` builds the pre-B-076
  # spelling, `meta["parent_uuid"]` only, which nothing but the migration reads.
  defp todo(title, attrs \\ %{}) do
    {links, meta} =
      cond do
        attrs[:parent] -> {[%{uuid: attrs[:parent], kind: "subtask_of"}], [%{}]}
        attrs[:legacy] -> {[], [%{"parent_uuid" => attrs[:legacy]}]}
        true -> {[], [%{}]}
      end

    TidBitFactory.build(%{title: title, status: attrs[:status], links: links, meta: meta})
  end

  test "children and progress read the subtask_of link" do
    parent = todo("parent")
    a = todo("a", %{parent: parent.uuid, status: "done"})
    b = todo("b", %{parent: parent.uuid})
    other = todo("other")
    all = [parent, a, b, other]

    assert Subtasks.children(all, parent.uuid) |> Enum.map(& &1.title) == ["a", "b"]
    assert Subtasks.progress(all, parent.uuid) == {1, 2}
    assert Subtasks.progress(all, other.uuid) == nil
    assert Subtasks.parent_uuids(all) == MapSet.new([parent.uuid])
  end

  # QA Q-029: a cancelled child is no work left, so it leaves the count;
  # a parent whose children are all cancelled has no pill.
  test "progress leaves cancelled children out" do
    parent = todo("parent")
    a = todo("a", %{parent: parent.uuid, status: "done"})
    b = todo("b", %{parent: parent.uuid, status: "done"})
    c = todo("c", %{parent: parent.uuid, status: "cancelled"})
    only = todo("only")
    gone = todo("gone", %{parent: only.uuid, status: "cancelled"})
    all = [parent, a, b, c, only, gone]

    assert Subtasks.progress(all, parent.uuid) == {2, 2}
    assert Subtasks.progress(all, only.uuid) == nil
    assert Subtasks.children(all, only.uuid) |> Enum.map(& &1.title) == ["gone"]
  end

  # T-76: the board reads every card's pill from one map; it must agree
  # with `progress/2` card by card, cancelled children and all.
  test "progress_by_parent agrees with progress for every TODO" do
    parent = todo("parent")
    a = todo("a", %{parent: parent.uuid, status: "done"})
    b = todo("b", %{parent: parent.uuid})
    c = todo("c", %{parent: parent.uuid, status: "cancelled"})
    only = todo("only")
    gone = todo("gone", %{parent: only.uuid, status: "cancelled"})
    grandchild = todo("grandchild", %{parent: a.uuid, status: "done"})
    lone = todo("lone")
    all = [parent, a, b, c, only, gone, grandchild, lone]

    by_parent = Subtasks.progress_by_parent(all)

    for todo <- all do
      assert Map.get(by_parent, todo.uuid) == Subtasks.progress(all, todo.uuid), todo.title
    end

    assert map_size(by_parent) == 2
  end

  defp linked(title, links, meta \\ [%{}]) do
    TidBitFactory.build(%{title: title, links: links, meta: meta})
  end

  defp link(uuid, kind, created), do: %{uuid: uuid, title: "t", kind: kind, created: created}

  test "the parent is the target of the subtask_of link (B-076)" do
    parent = todo("parent")
    child = linked("child", [link(parent.uuid, "subtask_of", "2026-10-01T09:00:00Z")])

    assert Subtasks.parent_uuid(child) == parent.uuid
    assert Subtasks.children([parent, child], parent.uuid) == [child]
  end

  test "mentions and untyped links are not parents" do
    other = todo("other")

    child =
      linked("child", [
        link(other.uuid, "mentions", "2026-10-01T09:00:00Z"),
        link(other.uuid, "", "2026-10-01T09:00:00Z")
      ])

    assert Subtasks.parent_uuid(child) == nil
  end

  test "with two subtask_of links the oldest wins" do
    child =
      linked("child", [
        link("newer", "subtask_of", "2026-10-05T09:00:00Z"),
        link("older", "subtask_of", "2026-10-01T09:00:00Z")
      ])

    assert Subtasks.parent_uuid(child) == "older"
  end

  test "meta parent_uuid alone is not a parent (only the migration reads it)" do
    assert Subtasks.parent_uuid(todo("legacy", %{legacy: "someone"})) == nil
  end

  test "the link outranks a stale meta parent_uuid" do
    child =
      linked(
        "child",
        [link("by-link", "subtask_of", "2026-10-01T09:00:00Z")],
        [%{"parent_uuid" => "by-meta"}]
      )

    assert Subtasks.parent_uuid(child) == "by-link"
  end

  describe "link_migration/1 (B-076: meta parent_uuid → subtask_of link)" do
    test "picks a meta-only child whose parent is live" do
      parent = todo("parent")
      child = todo("child", %{legacy: parent.uuid})

      assert Subtasks.link_migration([parent, child]) == {[{child, parent.uuid}], []}
    end

    test "skips a child that already has its link, or carries the marker" do
      parent = todo("parent")

      linked_child =
        linked(
          "linked",
          [link(parent.uuid, "subtask_of", "2026-10-01T09:00:00Z")],
          [%{"parent_uuid" => parent.uuid}]
        )

      # Detached since the migration: the marker stops a re-attach.
      detached =
        linked("detached", [], [
          %{"parent_uuid" => parent.uuid, "subtask_link_migrated" => "2026-10-14T09:00:00Z"}
        ])

      assert Subtasks.link_migration([parent, linked_child, detached]) == {[], []}
    end

    test "an untyped link to the parent does not count as migrated" do
      parent = todo("parent")

      child =
        linked("child", [link(parent.uuid, "", "2026-10-01T09:00:00Z")], [
          %{"parent_uuid" => parent.uuid}
        ])

      assert Subtasks.link_migration([parent, child]) == {[{child, parent.uuid}], []}
    end

    test "a missing, deleted or self parent leaves the child as an orphan" do
      gone = todo("gone")
      deleted = %{todo("deleted") | deleted?: true}
      missing = todo("missing", %{legacy: "no-such-uuid"})
      of_deleted = todo("of deleted", %{legacy: deleted.uuid})
      own = todo("own")
      own = %{own | meta: [%{"parent_uuid" => own.uuid}]}

      assert Subtasks.link_migration([gone, deleted, missing, of_deleted, own]) ==
               {[], [missing, of_deleted, own]}
    end
  end

  test "a TODO cannot parent itself or its ancestor" do
    grandparent = todo("gp")
    parent = todo("p", %{parent: grandparent.uuid})
    child = todo("c", %{parent: parent.uuid})
    all = [grandparent, parent, child]

    assert Subtasks.would_cycle?(all, child.uuid, child.uuid)
    # making the grandparent a subtask of its own grandchild loops
    assert Subtasks.would_cycle?(all, grandparent.uuid, child.uuid)
    refute Subtasks.would_cycle?(all, child.uuid, grandparent.uuid)
  end

  test "a corrupt stored cycle cannot hang the check" do
    a = todo("a")
    b = todo("b", %{parent: a.uuid})
    a = %{a | links: [%{uuid: b.uuid, kind: "subtask_of"}]}
    all = [a, b]

    # Bounded walk: answers rather than spinning.
    assert is_boolean(Subtasks.would_cycle?(all, a.uuid, b.uuid))
  end

  describe "descendants (B-076 piece 3)" do
    test "every descendant at any depth, deepest first, open ones apart" do
      root = todo("root")
      a = todo("a", %{parent: root.uuid})
      a1 = todo("a1", %{parent: a.uuid, status: "done"})
      a2 = todo("a2", %{parent: a.uuid, status: "blocked"})
      b = todo("b", %{parent: root.uuid, status: "cancelled"})
      b1 = todo("b1", %{parent: b.uuid})
      other = todo("other")
      all = [root, a, a1, a2, b, b1, other]

      titles = Subtasks.descendants(all, root.uuid) |> Enum.map(& &1.title)
      assert Enum.sort(titles) == ["a", "a1", "a2", "b", "b1"]
      # A child always comes before its parent, so writing in this order
      # never leaves a parent changed above a child that is not.
      assert Enum.find_index(titles, &(&1 == "a1")) < Enum.find_index(titles, &(&1 == "a"))
      assert Enum.find_index(titles, &(&1 == "b1")) < Enum.find_index(titles, &(&1 == "b"))

      # Open means not done and not cancelled; a cancelled child's own open
      # child still counts.
      assert Subtasks.open_descendants(all, root.uuid) |> Enum.map(& &1.title) |> Enum.sort() ==
               ["a", "a2", "b1"]

      assert Subtasks.descendants(all, other.uuid) == []
      assert Subtasks.open_descendants(all, a1.uuid) == []
    end

    test "a cycle already in stored data ends the walk" do
      a = TidBitFactory.build(%{title: "a"})
      b = todo("b", %{parent: a.uuid})
      a = %{a | links: [%{uuid: b.uuid, kind: "subtask_of"}]}

      assert Subtasks.descendants([a, b], a.uuid) |> Enum.map(& &1.title) == ["b"]
    end
  end

  describe "ancestors (B-165 piece 2)" do
    test "the chain of parents, nearest first, ending at a missing parent" do
      root = todo("root")
      a = todo("a", %{parent: root.uuid})
      a1 = todo("a1", %{parent: a.uuid})
      orphan = todo("orphan", %{parent: "gone"})
      all = [root, a, a1, orphan]

      assert Subtasks.ancestors(all, a1.uuid) == [a.uuid, root.uuid]
      assert Subtasks.ancestors(all, root.uuid) == []
      assert Subtasks.ancestors(all, orphan.uuid) == []
      assert Subtasks.ancestors(all, "unknown") == []
    end

    test "a cycle already in stored data names each member once" do
      a = TidBitFactory.build(%{title: "a"})
      b = todo("b", %{parent: a.uuid})
      a = %{a | links: [%{uuid: b.uuid, kind: "subtask_of"}]}
      c = todo("c", %{parent: b.uuid})

      assert Subtasks.ancestors([a, b, c], c.uuid) == [b.uuid, a.uuid]
      assert Subtasks.ancestors([a, b, c], a.uuid) == [b.uuid]
    end
  end

  describe "parent_candidates (B-076 piece 4b)" do
    test "titles like the draft, never the TODO, its subtree or its parent" do
      root = todo("Plan the garden")
      child = todo("Plan the garden beds", %{parent: root.uuid})
      grandchild = todo("Garden bed soil", %{parent: child.uuid})
      other = todo("Garden shed roof")
      gone = %{todo("Garden gnome") | deleted?: true}
      all = [root, child, grandchild, other, gone]

      titles = fn list -> list |> Enum.map(& &1.title) |> Enum.sort() end

      # The child: not itself, not its grandchild (that would loop), not
      # the root it already hangs off, never a deleted TODO.
      assert titles.(Subtasks.parent_candidates(all, child.uuid, "garden")) ==
               ["Garden shed roof"]

      # The root has no parent, so anything outside its own subtree.
      assert titles.(Subtasks.parent_candidates(all, root.uuid, "garden")) ==
               ["Garden shed roof"]

      assert titles.(Subtasks.parent_candidates(all, other.uuid, "garden")) ==
               ["Garden bed soil", "Plan the garden", "Plan the garden beds"]

      # Too short to match, as in the New TODO dialog.
      assert Subtasks.parent_candidates(all, other.uuid, "ga") == []
    end

    test "open TODOs come before done and cancelled ones, and the list is capped" do
      me = todo("Me")
      done = todo("Call the dentist", %{status: "done"})
      open = todo("Call the dentist again")
      cancelled = todo("Call the dentist back", %{status: "cancelled"})
      all = [me, done, open, cancelled]

      assert Subtasks.parent_candidates(all, me.uuid, "call the dentist")
             |> Enum.map(& &1.title) ==
               ["Call the dentist again", "Call the dentist", "Call the dentist back"]

      assert Subtasks.parent_candidates(all, me.uuid, "call the dentist", limit: 1) == [open]
    end

    # QA B-262: a done TODO typed in full stays on the list ahead of open
    # TODOs that match fewer of its words.
    test "a done TODO typed in full comes before open ones that match less" do
      me = todo("Me")
      done = todo("Renew car insurance", %{status: "done"})
      open = for thing <- ~w(tax loan lease rego warranty), do: todo("Renew car " <> thing)

      assert [^done | _] =
               Subtasks.parent_candidates([me, done | open], me.uuid, "renew car insurance")
    end

    # Q-025 piece b: the New TODO dialog's picker has no TODO yet, so nothing
    # is "below" it; only deleted TODOs and the parent the draft already
    # names are left out.
    test "a TODO not yet made can hang off any live TODO but the one it names" do
      root = todo("Plan the garden")
      child = todo("Plan the garden beds", %{parent: root.uuid})
      done = todo("Garden shed roof", %{status: "done"})
      gone = %{todo("Garden gnome") | deleted?: true}
      all = [done, root, child, gone]

      assert Subtasks.parent_candidates(all, nil, "garden") |> Enum.map(& &1.title) ==
               ["Plan the garden", "Plan the garden beds", "Garden shed roof"]

      assert Subtasks.parent_candidates(all, nil, "garden", parent: root.uuid)
             |> Enum.map(& &1.title) == ["Plan the garden beds", "Garden shed roof"]

      assert Subtasks.parent_candidates(all, nil, "ga") == []
    end
  end
end
