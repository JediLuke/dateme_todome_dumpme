defmodule TodoMe.RadixCache.TodoStoreTest do
  @moduledoc """
  The collection store's action vocabulary, against a throwaway memex.
  """
  use TodoMe.TestHelpers.MemexCase, async: false

  alias TodoMe.Core.Cursor

  setup do
    clear_todos!()
    TodoStore.pin(nil)
    TodoStore.set_filter(:all)
    TodoStore.set_search("")
    TodoStore.set_sort(:default)
    TodoStore.sync()
    :ok
  end

  describe "the snapshot" do
    test "publishes collection, query and cursor together" do
      create_todo!(%{title: "one", priority: 1})
      snapshot = TodoStore.sync()

      assert length(snapshot.all) == 1
      assert length(snapshot.visible) == 1
      assert length(snapshot.board) == 5
      assert snapshot.filter == :all
      # A snapshot always names a cursor when there is anything to point at.
      assert snapshot.cursor == hd(snapshot.all).uuid
    end

    test "the board carries every column even when empty" do
      create_todo!(%{title: "untriaged one"})
      keys = Enum.map(TodoStore.sync().board, fn {key, _title, _todos} -> key end)
      assert keys == [:untriaged, :in_progress, :blocked, :done, :cancelled]
    end
  end

  describe "search" do
    test "searches the whole collection, not the filtered subset" do
      # The default filter shows only the top 25 by priority; a search that
      # could only find what was already visible would be useless.
      create_todo!(%{title: "needle in the haystack", priority: 89})
      create_todo!(%{title: "something else", priority: 1})

      TodoStore.set_filter({:top_priority, 1})
      TodoStore.set_search("needle")

      assert TodoStore.sync().visible |> Enum.map(& &1.title) == ["needle in the haystack"]
    end

    test "the board draws only the search's matches, and all again once it is cleared" do
      # Merlinex M-397 (F-313), TodoMe T-143: the board follows the bar.
      create_todo!(%{title: "Alpha task"})
      create_todo!(%{title: "Beta task", status: "done"})

      titles = fn snapshot ->
        Map.new(snapshot.board, fn {key, _title, todos} -> {key, Enum.map(todos, & &1.title)} end)
      end

      TodoStore.set_search("Alpha")
      snapshot = TodoStore.sync()
      assert snapshot.match_count == 1

      assert titles.(snapshot) == %{
               untriaged: ["Alpha task"],
               in_progress: [],
               blocked: [],
               done: [],
               cancelled: []
             }

      TodoStore.set_search("x")
      assert TodoStore.sync() |> titles.() |> Map.values() |> Enum.all?(&(&1 == []))

      TodoStore.set_search("")
      assert %{untriaged: ["Alpha task"], done: ["Beta task"]} = titles.(TodoStore.sync())
    end

    test "on the board, a search that hides the cursor's card moves the cursor to a card it draws" do
      # Merlinex M-397 review: left on the hidden card, space completed it.
      create_todo!(%{title: "Alpha task"})
      create_todo!(%{title: "Beta task"})
      uuid = fn title -> Enum.find(TodoStore.sync().all, &(&1.title == title)).uuid end

      on_exit(fn -> TodoStore.cursor_view(:list) end)
      TodoStore.cursor_view(:kanban)
      TodoStore.set_cursor(uuid.("Beta task"))
      assert TodoStore.sync().cursor == uuid.("Beta task")

      TodoStore.set_search("Alpha")
      assert TodoStore.sync().cursor == uuid.("Alpha task")

      TodoStore.set_search("nothing matches this")
      assert TodoStore.sync().cursor == nil

      # A search made in the list, then the board.
      TodoStore.cursor_view(:list)
      TodoStore.set_search("Beta")
      TodoStore.cursor_view(:kanban)
      assert TodoStore.sync().cursor == uuid.("Beta task")

      # Without a query the board draws every TODO, and a cursor set on any
      # card stays there (QA B-238).
      TodoStore.set_search("")
      TodoStore.set_cursor(uuid.("Beta task"))
      assert TodoStore.sync().cursor == uuid.("Beta task")
    end

    test "clearing the search restores the filter" do
      create_todo!(%{title: "alpha", priority: 1})
      create_todo!(%{title: "beta"})

      TodoStore.set_filter(:needs_triage)
      TodoStore.set_search("alpha")
      assert TodoStore.sync().visible |> Enum.map(& &1.title) == ["alpha"]

      TodoStore.set_search("")
      assert TodoStore.sync().visible |> Enum.map(& &1.title) == ["beta"]
    end
  end

  # QA B-067: a similar title opened from the New TODO dialog must land in
  # the list, not in B-055's dead end.
  describe "reveal" do
    test "clears only what hides the TODO, then puts the cursor on it" do
      create_todo!(%{title: "alpha", priority: 1})
      create_todo!(%{title: "beta"})
      beta = uuid_of("beta")

      # The search alone hides it: the search goes, the filter stays.
      TodoStore.set_search("alpha")
      TodoStore.reveal(beta)
      snapshot = TodoStore.sync()
      assert {snapshot.search, snapshot.filter, snapshot.cursor} == {"", :all, beta}

      # The filter hides it too: that goes to All as well.
      TodoStore.set_filter(:high_priority)
      TodoStore.set_search("alpha")
      TodoStore.reveal(beta)
      snapshot = TodoStore.sync()
      assert {snapshot.search, snapshot.filter, snapshot.cursor} == {"", :all, beta}
      assert beta in Enum.map(snapshot.visible, & &1.uuid)

      # Already shown: only the cursor moves.
      TodoStore.set_filter(:needs_triage)
      TodoStore.reveal(beta)
      assert TodoStore.sync().filter == :needs_triage

      # An unknown uuid changes nothing.
      revision = TodoStore.sync().revision
      TodoStore.reveal("no-such-uuid")
      assert TodoStore.sync().revision == revision
    end
  end

  describe "the cursor" do
    setup do
      for title <- ~w(a b c), do: create_todo!(%{title: title, priority: 1})
      TodoStore.set_sort(:title_asc)
      TodoStore.sync()
      :ok
    end

    test "moves through the visible list and clamps at the ends" do
      first = uuid_of("a")
      TodoStore.set_cursor(first)

      TodoStore.move_cursor(:down, :list)
      assert TodoStore.sync().cursor == uuid_of("b")

      TodoStore.move_cursor(:up, :list)
      TodoStore.move_cursor(:up, :list)
      assert TodoStore.sync().cursor == first
    end

    test "survives a filter change by landing on something visible" do
      TodoStore.set_cursor(uuid_of("c"))
      TodoStore.set_search("a")
      snapshot = TodoStore.sync()

      assert snapshot.cursor == uuid_of("a")
      assert Enum.any?(snapshot.visible, &(&1.uuid == snapshot.cursor))
    end

    # QA B-180 / Q-039: a new sort starts at the top.
    test "a sort change puts it on the new first row" do
      TodoStore.set_cursor(uuid_of("a"))
      TodoStore.set_sort(:title_desc)
      assert TodoStore.sync().cursor == uuid_of("c")
    end

    test "picking the sort already in force leaves it where it is" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.set_sort(:title_asc)
      assert TodoStore.sync().cursor == uuid_of("b")
    end

    test "a sort change leaves it on the open TODO, and on the board's card" do
      TodoStore.pin(uuid_of("a"))
      TodoStore.set_cursor(uuid_of("a"))
      TodoStore.set_sort(:title_desc)
      assert TodoStore.sync().cursor == uuid_of("a")

      TodoStore.pin(nil)
      on_exit(fn -> TodoStore.cursor_view(:list) end)
      TodoStore.cursor_view(:kanban)
      TodoStore.set_sort(:title_asc)
      assert TodoStore.sync().cursor == uuid_of("a")
    end

    test "keeps its place when the TODO under it leaves the list" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.set_filter(:active)
      TodoStore.toggle_complete(uuid_of("b"))
      TodoStore.sync()

      # "b" completed out of the active filter; the cursor takes its row,
      # which is now "c" — not back to the top.
      assert TodoStore.sync().cursor == uuid_of("c")
    end

    # QA B-291: completing the highlighted parent under "is:open" leaves it
    # drawn only as its open subtask's context row; a cursor left there let
    # the next space reopen it.
    test "moves to the next match when a write leaves its TODO drawn only as context" do
      TodoStore.add_subtask(uuid_of("b"), "bb")
      wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "bb")) end)
      TodoStore.set_search("is:open")
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.sync()

      TodoStore.toggle_complete(uuid_of("b"))
      wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "b")).status == "done" end)
      snapshot = TodoStore.sync()
      titles = Map.new(snapshot.all, &{&1.uuid, &1.title})

      assert Enum.map(snapshot.rows, &{titles[&1.uuid], &1.context?}) ==
               [{"a", false}, {"b", true}, {"bb", false}, {"c", false}]

      assert snapshot.cursor == uuid_of("bb")
    end

    # P2-09: the same write under a Filter preset that hides done TODOs, the
    # parent shut, so its subtask is drawn only once the parent becomes
    # context.
    test "moves to the subtask when a filter write leaves its shut parent as context" do
      TodoStore.add_subtask(uuid_of("b"), "bb")
      wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "bb")) end)
      TodoStore.set_expanded(uuid_of("b"), false)
      TodoStore.set_filter(:active)
      TodoStore.set_cursor(uuid_of("b"))
      snapshot = TodoStore.sync()
      titles = Map.new(snapshot.all, &{&1.uuid, &1.title})
      assert Enum.map(snapshot.rows, &titles[&1.uuid]) == ["a", "b", "c"]

      TodoStore.toggle_complete(uuid_of("b"))
      wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "b")).status == "done" end)
      snapshot = TodoStore.sync()

      assert Enum.map(snapshot.rows, &{titles[&1.uuid], &1.context?}) ==
               [{"a", false}, {"b", true}, {"bb", false}, {"c", false}]

      assert snapshot.cursor == uuid_of("bb")
    end

    # P2-09: deleting a match drawn under a context parent lands on the next
    # match, before or after it, never on that dimmed parent.
    test "a delete under a context row lands on a match, not the parent" do
      TodoStore.add_subtask(uuid_of("b"), "quilt one")
      wait_until(fn -> uuid_of("quilt one") end)
      TodoStore.add_subtask(uuid_of("b"), "quilt two")
      wait_until(fn -> uuid_of("quilt two") end)
      TodoStore.set_search("quilt")
      TodoStore.set_cursor(uuid_of("quilt one"))
      snapshot = TodoStore.sync()
      titles = Map.new(snapshot.all, &{&1.uuid, &1.title})

      assert Enum.map(snapshot.rows, &{titles[&1.uuid], &1.context?}) ==
               [{"b", true}, {"quilt one", false}, {"quilt two", false}]

      two = uuid_of("quilt two")
      TodoStore.delete_todo(uuid_of("quilt one"))
      wait_until(fn -> is_nil(uuid_of("quilt one")) end)
      assert TodoStore.sync().cursor == two

      TodoStore.add_subtask(uuid_of("b"), "quilt zz")
      wait_until(fn -> uuid_of("quilt zz") end)
      TodoStore.set_cursor(uuid_of("quilt zz"))
      TodoStore.sync()
      TodoStore.delete_todo(uuid_of("quilt zz"))
      wait_until(fn -> is_nil(uuid_of("quilt zz")) end)
      assert TodoStore.sync().cursor == two
    end

    # P2-09: Complete all under "is:open" takes the parent and its subtask out
    # of the list together; the highlight goes on to the next row.
    test "Complete all under is:open moves on past the finished subtree" do
      TodoStore.add_subtask(uuid_of("b"), "bb")
      wait_until(fn -> uuid_of("bb") end)
      TodoStore.set_search("is:open")
      TodoStore.set_cursor(uuid_of("b"))
      snapshot = TodoStore.sync()
      titles = Map.new(snapshot.all, &{&1.uuid, &1.title})
      assert Enum.map(snapshot.rows, &titles[&1.uuid]) == ["a", "b", "bb", "c"]

      TodoStore.complete_all(uuid_of("b"))
      wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "bb")).status == "done" end)
      snapshot = TodoStore.sync()

      assert Enum.map(snapshot.rows, &titles[&1.uuid]) == ["a", "c"]
      assert snapshot.cursor == uuid_of("c")
    end

    test "is nil when nothing is visible" do
      TodoStore.set_search("nothing matches this")
      snapshot = TodoStore.sync()
      assert snapshot.visible == []
      assert snapshot.cursor == nil
    end

    # QA Q-027: while the details pane shows a TODO, it and the cursor are one
    # "current" TODO, so a query that hides it leaves the cursor on it.
    test "stays on the open TODO when a search or filter hides it" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.pin(uuid_of("b"))

      TodoStore.set_search("c")
      snapshot = TodoStore.sync()
      assert Enum.map(snapshot.visible, & &1.title) == ["c"]
      assert snapshot.cursor == uuid_of("b")

      TodoStore.set_search("")
      TodoStore.set_filter(:done)
      assert TodoStore.sync().cursor == uuid_of("b")

      # Shown again: the cursor is simply on its row.
      TodoStore.set_filter(:all)
      assert TodoStore.sync().cursor == uuid_of("b")
    end

    test "stays on the open TODO through a write that hides it, and through later writes" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.pin(uuid_of("b"))
      TodoStore.set_filter(:active)

      TodoStore.toggle_complete(uuid_of("b"))
      assert TodoStore.sync().cursor == uuid_of("b")

      TodoStore.update_todo(uuid_of("b"), %{title: "b2"})
      TodoStore.sync()
      assert TodoStore.sync().cursor == uuid_of("b2")
    end

    test "steps from a hidden open TODO onto the first row, then follows the list" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.pin(uuid_of("b"))
      TodoStore.set_search("c")
      TodoStore.sync()

      TodoStore.move_cursor(:down, :list)
      assert TodoStore.sync().cursor == uuid_of("c")
    end

    test "leaves a cursor that isn't on the open TODO to the list" do
      TodoStore.set_cursor(uuid_of("c"))
      TodoStore.pin(uuid_of("b"))

      TodoStore.set_search("a")
      assert TodoStore.sync().cursor == uuid_of("a")
    end

    test "lets the cursor go once the pane closes" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.pin(uuid_of("b"))
      TodoStore.pin(nil)

      TodoStore.set_search("c")
      assert TodoStore.sync().cursor == uuid_of("c")
    end

    test "lets a deleted open TODO go to its neighbour" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.pin(uuid_of("b"))

      TodoStore.delete_todo(uuid_of("b"))
      TodoStore.sync()
      assert TodoStore.sync().cursor == uuid_of("c")
    end
  end

  describe "writes" do
    test "toggle_complete marks done and back to untriaged" do
      todo = create_todo!(%{title: "toggle me"})

      TodoStore.toggle_complete(todo.uuid)
      assert reload(todo.uuid).status == "done"

      TodoStore.toggle_complete(todo.uuid)
      assert reload(todo.uuid).status == nil
    end

    test "move_cursor_status walks the TODO across board columns" do
      todo = create_todo!(%{title: "walk me"})
      TodoStore.set_cursor(todo.uuid)
      assert Cursor.column_of(todo.uuid, TodoStore.sync().board) == :untriaged

      TodoStore.move_cursor_status(1)
      assert reload(todo.uuid).status == "in_progress"

      TodoStore.move_cursor_status(1)
      assert reload(todo.uuid).status == "blocked"

      TodoStore.move_cursor_status(-1)
      assert reload(todo.uuid).status == "in_progress"
    end

    test "move_cursor_status writes nothing at the edges of the board" do
      todo = create_todo!(%{title: "at the edge"})
      TodoStore.set_cursor(todo.uuid)
      revision = TodoStore.sync().revision

      TodoStore.move_cursor_status(-1)
      # Untriaged is the leftmost column: no adjacent column, so no write and
      # therefore no new snapshot.
      assert TodoStore.sync().revision == revision
      assert reload(todo.uuid).status == nil
    end

    test "creation is validated in the store, not only in the dialog" do
      TodoStore.create_todo(%{title: "   "})
      snapshot = TodoStore.sync()

      assert snapshot.last_error =~ "Title"
      assert snapshot.all == []
    end
  end

  # Merlinex M-341, F-261: another program soft-deletes a TODO (no event), the
  # list still shows it, and each Todos-view gesture wrote into the deleted
  # row without a word. Each writer now refuses it in the details editor's
  # words (M-338), writes nothing, and the refresh drops the row.
  describe "a TODO deleted elsewhere" do
    defp deleted_elsewhere!(title) do
      todo = create_todo!(%{title: title})
      {:ok, _} = Memelex.My.Wiki.delete(stored(todo.uuid))
      deleted = stored(todo.uuid)
      assert deleted.deleted?
      # The list has not heard: memelex announces no delete (QA B-041).
      assert Enum.any?(TodoStore.sync().all, &(&1.uuid == todo.uuid))
      deleted
    end

    defp assert_refused(before, title) do
      snapshot = TodoStore.sync()
      assert snapshot.last_error == ~s("#{title}" was deleted elsewhere)
      refute Enum.any?(snapshot.all, &(&1.uuid == before.uuid))

      after_ = stored(before.uuid)
      assert after_.deleted?

      assert {after_.status, after_.meta, after_.links, after_.modified} ==
               {before.status, before.meta, before.links, before.modified}
    end

    test "the checkbox, Status and Complete write nothing into it" do
      for {gesture, n} <- [
            {&TodoStore.toggle_complete/1, 1},
            {&TodoStore.set_status(&1, "blocked"), 2},
            {&TodoStore.mark_complete/1, 3}
          ] do
        title = "gone status #{n}"
        before = deleted_elsewhere!(title)
        gesture.(before.uuid)
        assert_refused(before, title)
      end
    end

    test "Priority, Due and Planned write nothing into it" do
      for {gesture, n} <- [
            {&TodoStore.set_priority(&1, 2), 1},
            {&TodoStore.set_due_date(&1, ~D[2026-12-11]), 2},
            {&TodoStore.set_planned_date(&1, ~D[2026-12-12]), 3}
          ] do
        title = "gone field #{n}"
        before = deleted_elsewhere!(title)
        gesture.(before.uuid)
        assert_refused(before, title)
      end
    end

    test "blocked-by, make-subtask-of and the details Save write nothing into it" do
      other = create_todo!(%{title: "still here"})

      for {gesture, n} <- [
            {&TodoStore.add_blocker(&1, other.uuid), 1},
            {&TodoStore.set_parent(&1, other.uuid), 2},
            {&TodoStore.update_todo(&1, %{title: "renamed"}), 3}
          ] do
        title = "gone link #{n}"
        before = deleted_elsewhere!(title)
        gesture.(before.uuid)
        assert_refused(before, title)
      end

      # The live TODO named in the links got no backlink either.
      assert stored(other.uuid).links in [nil, []]
    end

    test "the subtask box makes no live child under it" do
      before = deleted_elsewhere!("gone parent")
      TodoStore.add_subtask(before.uuid, "orphan kid")
      assert_refused(before, "gone parent")
      refute Enum.any?(TodoStore.sync().all, &(&1.title == "orphan kid"))
    end

    test "a live TODO is still written (control)" do
      todo = create_todo!(%{title: "live one"})
      TodoStore.set_priority(todo.uuid, 2)

      wait_until(fn ->
        stored(todo.uuid).meta |> List.wrap() |> List.first() |> then(&(&1["priority"] == 2))
      end)

      assert TodoStore.sync().last_error == nil
    end
  end

  # QA B-132: every memex save casts a refresh, and each was a full reload,
  # so a burst of 1000 writes queued 1000 reloads and froze the store for
  # minutes.
  describe "refresh" do
    test "refreshes waiting together cost one reload, not one each" do
      create_todo!(%{title: "something to read"})
      store = Process.whereis(TodoStore)
      fetch_all = {TodoMe.Memex.TODOs, :fetch_all, 0}

      on_exit(fn -> :erlang.trace_pattern(fetch_all, false, [:local]) end)
      :erlang.trace_pattern(fetch_all, true, [:local])
      :erlang.trace(store, true, [:call])

      :sys.suspend(store)
      Enum.each(1..50, fn _ -> TodoStore.refresh() end)
      :sys.resume(store)
      TodoStore.sync()
      :erlang.trace(store, false, [:call])

      # A late event from setup's clearing may still add one.
      assert count_fetch_alls(0) in 1..2
    end
  end

  describe "subtasks (B-076)" do
    test "a subtask is created with its subtask_of link and no meta parent_uuid" do
      parent = create_todo!(%{title: "parent"})
      TodoStore.add_subtask(parent.uuid, "child")
      child = wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "child")) end)

      {:ok, stored} = TodoMe.Memex.TODOs.get(child.uuid)

      assert [%{uuid: parent_uuid, kind: "subtask_of"}] = stored.links
      assert parent_uuid == parent.uuid
      refute Enum.any?(List.wrap(stored.meta), &(is_map(&1) and Map.has_key?(&1, "parent_uuid")))
      assert TodoMe.Core.Subtasks.parent_uuid(stored) == parent.uuid
    end
  end

  describe "description links (B-075)" do
    test "a memex:// link in a description is a mention, kept in step with every edit" do
      target = create_todo!(%{title: "link target"})
      other = create_todo!(%{title: "other target"})
      parent = create_todo!(%{title: "parent"})
      TodoStore.add_subtask(parent.uuid, "child")
      child = wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.title == "child")) end)
      subtask_of = {parent.uuid, "subtask_of"}

      # The editor's Save: the link becomes a mention beside the subtask link,
      # and the target's backlinks show it.
      link = TodoMe.Core.Links.link("link target", target.uuid)
      TodoStore.update_todo(child.uuid, %{description: "see " <> link})

      wait_until(fn ->
        stored_links(child.uuid) == MapSet.new([subtask_of, {target.uuid, "mentions"}])
      end)

      {:ok, stored_target} = TodoMe.Memex.TODOs.get(target.uuid)
      assert Enum.any?(stored_target.backlinks || [], &(&1.uuid == child.uuid))

      # Pointing it elsewhere moves the mention; editing the last link out
      # clears it, and the subtask link survives both.
      TodoStore.update_todo(child.uuid, %{
        description: TodoMe.Core.Links.link("other", other.uuid)
      })

      wait_until(fn ->
        stored_links(child.uuid) == MapSet.new([subtask_of, {other.uuid, "mentions"}])
      end)

      TodoStore.update_todo(child.uuid, %{description: "no links now"})
      wait_until(fn -> stored_links(child.uuid) == MapSet.new([subtask_of]) end)
    end

    test "a TODO created with a link in its description mentions the target" do
      target = create_todo!(%{title: "created target"})
      link = TodoMe.Core.Links.link("created target", target.uuid)
      todo = create_todo!(%{title: "creator", description: "ask " <> link})

      wait_until(fn -> stored_links(todo.uuid) == MapSet.new([{target.uuid, "mentions"}]) end)
    end
  end

  # QA INBOX U-011, B-275 piece 2. U-008's condition holds: "ensure we dont
  # delete anything", so every write here keeps every other link.
  describe "blocked_by links (B-275)" do
    test "add_blocker adds a link beside every other; remove_blocker drops only it" do
      parent = create_todo!(%{title: "bb parent"})
      target = create_todo!(%{title: "bb mention"})
      first = create_todo!(%{title: "bb first"})
      second = create_todo!(%{title: "bb second"})
      TodoStore.add_subtask(parent.uuid, "bb waiting")
      waiting = wait_until(fn -> uuid_of("bb waiting") end)
      link = TodoMe.Core.Links.link("bb mention", target.uuid)
      TodoStore.update_todo(waiting, %{description: "see " <> link})
      before = MapSet.new([{parent.uuid, "subtask_of"}, {target.uuid, "mentions"}])
      wait_until(fn -> stored_links(waiting) == before end)

      TodoStore.add_blocker(waiting, first.uuid)
      TodoStore.add_blocker(waiting, second.uuid)

      both =
        MapSet.union(
          before,
          MapSet.new([{first.uuid, "blocked_by"}, {second.uuid, "blocked_by"}])
        )

      wait_until(fn -> stored_links(waiting) == both end)

      # The same link again writes nothing; a description save keeps it.
      TodoStore.add_blocker(waiting, first.uuid)
      TodoStore.update_todo(waiting, %{description: "still " <> link})
      wait_until(fn -> stored(waiting).data =~ "still" end)
      assert stored_links(waiting) == both

      TodoStore.remove_blocker(waiting, first.uuid)

      wait_until(fn ->
        stored_links(waiting) == MapSet.put(before, {second.uuid, "blocked_by"})
      end)

      lines = logs(stored(waiting))
      assert Enum.count(lines, &(&1 =~ "Blocked by: + " and &1 =~ first.uuid)) == 1
      assert Enum.any?(lines, &(&1 =~ "Blocked by: − " and &1 =~ "bb first"))
      assert stored_links(first.uuid) == MapSet.new()
      refute stored(first.uuid).deleted?
      assert TodoStore.sync().last_error == nil
    end

    test "the snapshot counts each TODO's open blockers, for the badge" do
      waiting = create_todo!(%{title: "wb waiting"})
      first = create_todo!(%{title: "wb first"})
      second = create_todo!(%{title: "wb second"})

      TodoStore.add_blocker(waiting.uuid, first.uuid)
      TodoStore.add_blocker(waiting.uuid, second.uuid)
      wait_until(fn -> TodoStore.sync().waiting[waiting.uuid] == 2 end)
      refute Map.has_key?(TodoStore.sync().waiting, first.uuid)

      TodoStore.toggle_complete(first.uuid)
      wait_until(fn -> TodoStore.sync().waiting[waiting.uuid] == 1 end)
    end

    test "add_blocker refuses a loop or itself, writes nothing and says why" do
      a = create_todo!(%{title: "loop a"})
      b = create_todo!(%{title: "loop b"})
      c = create_todo!(%{title: "loop c"})
      TodoStore.add_blocker(b.uuid, a.uuid)
      TodoStore.add_blocker(c.uuid, b.uuid)
      wait_until(fn -> stored_links(c.uuid) == MapSet.new([{b.uuid, "blocked_by"}]) end)

      TodoStore.add_blocker(a.uuid, c.uuid)
      message = wait_until(fn -> TodoStore.sync().last_error end)
      assert message == ~s(Would make a loop: "loop c" already waits on "loop a")
      assert stored_links(a.uuid) == MapSet.new()

      TodoStore.add_blocker(a.uuid, a.uuid)
      TodoStore.add_blocker(a.uuid, "no-such-uuid")
      wait_until(fn -> TodoStore.sync().last_error =~ "No such TODO" end)
      assert stored_links(a.uuid) == MapSet.new()
    end

    # The pane's × on "(deleted TODO)" (piece 3a): the history still names it.
    test "removing a deleted blocker's link names it in the history" do
      waiting = create_todo!(%{title: "gone waiting"})
      blocker = create_todo!(%{title: "gone blocker"})
      TodoStore.add_blocker(waiting.uuid, blocker.uuid)

      wait_until(fn ->
        stored_links(waiting.uuid) == MapSet.new([{blocker.uuid, "blocked_by"}])
      end)

      TodoStore.delete_todo(blocker.uuid)
      wait_until(fn -> stored(blocker.uuid).deleted? end)

      TodoStore.remove_blocker(waiting.uuid, blocker.uuid)
      wait_until(fn -> stored_links(waiting.uuid) == MapSet.new() end)

      assert Enum.any?(
               logs(stored(waiting.uuid)),
               &(&1 =~ ~s(Blocked by: − "gone blocker" \(#{blocker.uuid}\)))
             )
    end
  end

  # QA B-165 piece 2: the store keeps which parents are open and publishes
  # the tree's rows beside `visible`.
  describe "the tree (B-165)" do
    # A parent with two children linked by `set_parent`, shut again: a move
    # opens the new parent (QA Q-025 piece c), and these start collapsed.
    defp family! do
      for title <- ["kin parent", "kin one", "kin two"], do: create_todo!(%{title: title})
      parent = uuid_of("kin parent")
      TodoStore.set_parent(uuid_of("kin one"), parent)
      TodoStore.set_parent(uuid_of("kin two"), parent)

      wait_until(fn ->
        Enum.all?(["kin one", "kin two"], &(parent_named(&1) == parent))
      end)

      if MapSet.member?(TodoStore.sync().expanded, parent), do: TodoStore.toggle_expanded(parent)
      wait_until(fn -> not MapSet.member?(TodoStore.sync().expanded, parent) end)
      parent
    end

    defp parent_named(title) do
      todo = Enum.find(TodoStore.sync().all, &(&1.title == title))
      todo && TodoMe.Core.Subtasks.parent_uuid(todo)
    end

    defp tree_rows do
      snap = TodoStore.sync()
      title = Map.new(snap.all, &{&1.uuid, &1.title})
      Enum.map(snap.rows, &{title[&1.uuid], &1.depth, &1.caret})
    end

    test "a parent starts collapsed; toggle_expanded opens and shuts it" do
      parent = family!()
      assert tree_rows() == [{"kin parent", 0, :collapsed}]

      TodoStore.toggle_expanded(parent)

      assert tree_rows() == [
               {"kin parent", 0, :expanded},
               {"kin one", 1, :none},
               {"kin two", 1, :none}
             ]

      assert MapSet.member?(TodoStore.sync().expanded, parent)

      TodoStore.toggle_expanded(parent)
      assert tree_rows() == [{"kin parent", 0, :collapsed}]
    end

    # QA B-165 piece 4: → and ← say which, so a second press that outran the
    # snapshot can't flip the row back.
    test "set_expanded opens or shuts, and saying it twice changes nothing" do
      parent = family!()

      TodoStore.set_expanded(parent, true)
      TodoStore.set_expanded(parent, true)
      assert [{"kin parent", 0, :expanded} | _children] = tree_rows()

      TodoStore.set_expanded(parent, false)
      TodoStore.set_expanded(parent, false)
      assert tree_rows() == [{"kin parent", 0, :collapsed}]
    end

    test "an unknown uuid opens nothing" do
      family!()
      revision = TodoStore.sync().revision
      TodoStore.toggle_expanded("no-such-uuid")
      assert TodoStore.sync().revision == revision
    end

    test "a new subtask opens its parent and every ancestor, so its row is drawn" do
      parent = family!()
      TodoStore.add_subtask(uuid_of("kin one"), "kin grandchild")
      wait_until(fn -> uuid_of("kin grandchild") end)

      assert tree_rows() == [
               {"kin parent", 0, :expanded},
               {"kin one", 1, :expanded},
               {"kin grandchild", 2, :none},
               {"kin two", 1, :none}
             ]

      assert MapSet.subset?(MapSet.new([parent, uuid_of("kin one")]), TodoStore.sync().expanded)
    end

    test "a search for a child draws its parent as a context row" do
      family!()
      TodoStore.set_search("kin two")
      wait_until(fn -> TodoStore.sync().search == "kin two" end)

      assert [%{context?: true, hidden: 1}, %{context?: false}] = TodoStore.sync().rows
      assert tree_rows() == [{"kin parent", 0, :expanded}, {"kin two", 1, :none}]
    end
  end

  describe "a parent's subtree (B-076 piece 3)" do
    # parent → a → a1, parent → b (done); a bystander outside the tree.
    # Returns each title's uuid, read while they are all still live.
    defp tree! do
      parent = create_todo!(%{title: "tree parent"})
      TodoStore.add_subtask(parent.uuid, "tree a")
      wait_until(fn -> uuid_of("tree a") end)
      TodoStore.add_subtask(uuid_of("tree a"), "tree a1")
      TodoStore.add_subtask(parent.uuid, "tree b")
      wait_until(fn -> uuid_of("tree b") && uuid_of("tree a1") end)
      TodoStore.set_status(uuid_of("tree b"), "done")
      create_todo!(%{title: "bystander"})
      wait_until(fn -> status_named("tree b") == "done" end)

      Map.new(["tree parent", "tree a", "tree a1", "tree b", "bystander"], &{&1, uuid_of(&1)})
    end

    defp status_named(title), do: Enum.find(TodoStore.sync().all, &(&1.title == title)).status

    defp stored(uuid) do
      {:ok, tidbit} = TodoMe.Memex.TODOs.get(uuid)
      tidbit
    end

    test "complete_all completes the TODO and every open descendant, and nothing else" do
      ids = tree!()
      TodoStore.complete_all(ids["tree parent"])
      wait_until(fn -> status_named("tree parent") == "done" end)

      for title <- ["tree parent", "tree a", "tree a1", "tree b"],
          do: assert(status_named(title) == "done", title)

      assert status_named("bystander") == nil
      # b was done already: no second "Status" line for it.
      assert Enum.count(logs(stored(ids["tree b"])), &String.starts_with?(&1, "Status")) == 1
    end

    test "delete_all soft-deletes the whole subtree, and nothing else" do
      ids = tree!()
      TodoStore.delete_all(ids["tree parent"])
      wait_until(fn -> uuid_of("tree parent") == nil end)

      for title <- ["tree parent", "tree a", "tree a1", "tree b"] do
        tidbit = stored(ids[title])
        assert tidbit.deleted?, title
        assert List.last(logs(tidbit)) == "Deleted"
      end

      assert Enum.map(TodoStore.sync().all, & &1.title) == ["bystander"]
    end

    test "delete_keeping_children moves the direct children up, then deletes only the TODO" do
      ids = tree!()
      # One level down, so the children move to a parent, not to top level.
      TodoStore.delete_keeping_children(ids["tree a"])
      wait_until(fn -> uuid_of("tree a") == nil end)

      assert stored(ids["tree a"]).deleted?
      a1 = stored(ids["tree a1"])
      refute a1.deleted?
      assert TodoMe.Core.Subtasks.parent_uuid(a1) == ids["tree parent"]
      assert [%{kind: "subtask_of"}] = a1.links
      # The dropped link is on record.
      assert Enum.any?(logs(a1), &(&1 =~ ids["tree a"] and &1 =~ "tree parent"))

      # From the top, the children become top-level and keep their own.
      TodoStore.delete_keeping_children(ids["tree parent"])
      wait_until(fn -> uuid_of("tree parent") == nil end)

      for title <- ["tree a1", "tree b"] do
        tidbit = stored(ids[title])
        refute tidbit.deleted?, title
        assert TodoMe.Core.Subtasks.parent_uuid(tidbit) == nil, title
      end

      assert Enum.sort(Enum.map(TodoStore.sync().all, & &1.title)) ==
               ["bystander", "tree a1", "tree b"]
    end

    test "set_parent detaches to top level and reparents, logging the old parent each time" do
      ids = tree!()
      TodoStore.set_parent(ids["tree a1"], nil)

      wait_until(fn -> TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree a1"])) == nil end)
      a1 = stored(ids["tree a1"])
      refute a1.deleted?
      assert a1.links == []
      assert Enum.any?(logs(a1), &(&1 =~ ids["tree a"] and &1 =~ "top level"))
      refute stored(ids["tree a"]).deleted?

      TodoStore.set_parent(ids["tree a1"], ids["bystander"])
      wait_until(fn -> TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree a1"])) != nil end)
      assert TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree a1"])) == ids["bystander"]
    end

    # Its own parent deleted by another client, the TODO's children go to
    # the top level, not under the deleted TODO (QA B-380).
    test "delete_keeping_children under a deleted parent moves the children to the top level" do
      ids = tree!()
      Memelex.My.Wiki.delete(stored(ids["tree parent"]))
      assert stored(ids["tree parent"]).deleted?
      # Memelex never announces a delete (QA B-041): the store reloads.
      TodoStore.refresh()
      wait_until(fn -> uuid_of("tree parent") == nil end)

      TodoStore.delete_keeping_children(ids["tree a"])
      wait_until(fn -> stored(ids["tree a"]).deleted? end)

      a1 = stored(ids["tree a1"])
      refute a1.deleted?
      assert a1.links == []
      assert List.last(logs(a1)) =~ ~r/^Parent: "tree a" \(.*\) → top level$/
    end

    # A descendant another program deleted is still in the list (a soft
    # delete fires no event), and each write refuses it (M-341): the gesture
    # stopped there, half done, the TODO itself never completed or deleted
    # (Merlinex M-354, F-273). The deleted one is already gone: skipped.
    test "complete_all skips a descendant deleted elsewhere and completes the rest" do
      ids = tree!()
      Memelex.My.Wiki.delete(stored(ids["tree a1"]))
      TodoStore.complete_all(ids["tree parent"])
      wait_until(fn -> status_named("tree parent") == "done" end)

      assert status_named("tree a") == "done"
      a1 = stored(ids["tree a1"])
      assert a1.deleted?
      refute Enum.any?(logs(a1), &String.starts_with?(&1, "Status")), "no write into the deleted one"
      assert TodoStore.sync().last_error == nil
    end

    test "delete_all skips a descendant deleted elsewhere and deletes the rest" do
      ids = tree!()
      Memelex.My.Wiki.delete(stored(ids["tree a1"]))
      TodoStore.delete_all(ids["tree parent"])
      wait_until(fn -> uuid_of("tree parent") == nil end)

      for title <- ["tree parent", "tree a", "tree a1", "tree b"], do: assert(stored(ids[title]).deleted?, title)
      refute Enum.any?(logs(stored(ids["tree a1"])), &(&1 == "Deleted")), "no write into the deleted one"
      assert Enum.map(TodoStore.sync().all, & &1.title) == ["bystander"]
    end

    test "delete_keeping_children skips a child deleted elsewhere, moves the rest up and deletes the TODO" do
      ids = tree!()
      Memelex.My.Wiki.delete(stored(ids["tree b"]))
      TodoStore.delete_keeping_children(ids["tree parent"])
      wait_until(fn -> uuid_of("tree parent") == nil end)

      assert stored(ids["tree parent"]).deleted?
      a = stored(ids["tree a"])
      refute a.deleted?
      assert TodoMe.Core.Subtasks.parent_uuid(a) == nil
      b = stored(ids["tree b"])
      assert b.deleted?
      assert TodoMe.Core.Subtasks.parent_uuid(b) == ids["tree parent"], "no write into the deleted one"
      assert Enum.sort(Enum.map(TodoStore.sync().all, & &1.title)) == ["bystander", "tree a", "tree a1"]
    end

    # Another memex client deleted the parent and left the link: the move
    # names the deleted parent by its title, not a bare uuid (QA B-379).
    test "set_parent away from a deleted parent names it in the history" do
      ids = tree!()
      Memelex.My.Wiki.delete(stored(ids["tree a"]))
      assert stored(ids["tree a"]).deleted?

      TodoStore.set_parent(ids["tree a1"], ids["bystander"])

      wait_until(fn ->
        TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree a1"])) == ids["bystander"]
      end)

      assert Enum.any?(
               logs(stored(ids["tree a1"])),
               &(&1 ==
                   ~s(Parent: "tree a" \(#{ids["tree a"]}\) → "bystander" \(#{ids["bystander"]}\)))
             )
    end

    # A TODO moved under a collapsed parent stays drawn, in the same publish
    # as the move: the list read the move alone as the TODO dropped by the
    # filters (QA Q-025 piece c).
    test "set_parent opens the new parent's row, and every row above it" do
      ids = tree!()
      refute MapSet.member?(TodoStore.sync().expanded, ids["bystander"])

      TodoStore.set_parent(ids["tree b"], ids["bystander"])
      wait_until(fn -> TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree b"])) != nil end)
      assert MapSet.member?(TodoStore.sync().expanded, ids["bystander"])

      TodoStore.set_parent(ids["bystander"], ids["tree a1"])
      wait_until(fn -> TodoMe.Core.Subtasks.parent_uuid(stored(ids["bystander"])) != nil end)
      expanded = TodoStore.sync().expanded
      assert Enum.all?([ids["tree a1"], ids["tree a"], ids["tree parent"]], &(&1 in expanded))
    end

    test "set_parent refuses a loop, writes nothing and says why" do
      ids = tree!()
      TodoStore.set_parent(ids["tree parent"], ids["tree a1"])

      assert wait_until(fn -> TodoStore.sync().last_error end) =~ "subtask"
      assert TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree parent"])) == nil
      assert TodoMe.Core.Subtasks.parent_uuid(stored(ids["tree a1"])) == ids["tree a"]
    end
  end

  describe "history (B-048)" do
    test "each write logs one line, and a date write keeps its day tag" do
      uuid = create_todo!(%{title: "logged"}).uuid
      assert {:ok, _} = TodoMe.Memex.TODOs.set_due_date(uuid, ~D[2026-10-20])
      assert {:ok, _} = TodoMe.Memex.TODOs.set_due_date(uuid, ~D[2026-10-21])
      # No change, no line.
      assert {:ok, _} = TodoMe.Memex.TODOs.set_due_date(uuid, ~D[2026-10-21])
      assert {:ok, _} = TodoMe.Memex.TODOs.set_priority(uuid, 2)

      {:ok, todo} = TodoMe.Memex.TODOs.get(uuid)

      assert logs(todo) == [
               "Created",
               "Due set to 2026-10-20",
               "Due: 2026-10-20 → 2026-10-21",
               "Priority: none → P2"
             ]

      # The log saves the whole struct; it must be the one that has the tag.
      assert "2026-10-21" in todo.tags
      refute "2026-10-20" in todo.tags
    end

    test "a legacy week plan is logged as the week it was (QA B-151)" do
      week = %{"the_week_beginning_on" => "2026-10-11"}
      created = create_todo!(%{title: "week planned"})
      {:ok, _} = Memelex.My.Wiki.update(created, %{merge_meta: %{"planned_date" => week}})
      uuid = created.uuid

      # The plan's own Sunday as a day is still a change: the week is gone.
      assert {:ok, _} = TodoMe.Memex.TODOs.set_planned_date(uuid, ~D[2026-10-11])
      {:ok, dated} = TodoMe.Memex.TODOs.get(uuid)
      {:ok, _} = Memelex.My.Wiki.update(dated, %{merge_meta: %{"planned_date" => week}})
      assert {:ok, _} = TodoMe.Memex.TODOs.set_planned_date(uuid, nil)

      {:ok, todo} = TodoMe.Memex.TODOs.get(uuid)

      assert logs(todo) == [
               "Created",
               "Planned: week of 2026-10-11 → 2026-10-11",
               "Planned cleared (was week of 2026-10-11)"
             ]
    end

    test "a delete is logged, and the TODO stays deleted" do
      uuid = create_todo!(%{title: "doomed and logged"}).uuid
      TodoStore.delete_todo(uuid)
      wait_until(fn -> uuid_of("doomed and logged") == nil end)

      wait_until(fn ->
        {:ok, todo} = TodoMe.Memex.TODOs.get(uuid)
        List.last(logs(todo)) == "Deleted"
      end)

      {:ok, todo} = TodoMe.Memex.TODOs.get(uuid)
      assert todo.deleted?
      assert uuid_of("doomed and logged") == nil
    end
  end

  describe "the subtask link migration (B-076)" do
    alias TodoMe.TestHelpers.MemexSeeder

    test "only adds: every tidbit, tag, meta key and link survives, and a rerun is a no-op" do
      create_todo!(%{title: "legacy parent", tags: ["errand"], priority: 2})
      create_todo!(%{title: "legacy child", tags: ["errand"], priority: 3})
      create_todo!(%{title: "linked legacy child"})
      create_todo!(%{title: "doomed parent"})
      create_todo!(%{title: "orphan child"})
      MemexSeeder.plant_legacy_subtask!("legacy child", "legacy parent")
      MemexSeeder.plant_legacy_subtask!("linked legacy child", "legacy parent", true)
      MemexSeeder.plant_legacy_subtask!("orphan child", "doomed parent")
      doomed = uuid_of("doomed parent")
      TodoStore.delete_todo(doomed)
      wait_until(fn -> uuid_of("doomed parent") == nil end)

      before = memex_snapshot()
      assert {:ok, 2} = TodoMe.Memex.TODOs.migrate_subtask_links()
      once = memex_snapshot()

      for {uuid, old} <- before do
        new = Map.fetch!(once, uuid)
        assert Map.take(new, [:title, :data, :status]) == Map.take(old, [:title, :data, :status])
        assert MapSet.subset?(old.tags, new.tags)
        assert Map.take(new.meta, Map.keys(old.meta)) == old.meta
        assert MapSet.subset?(old.links, new.links)
      end

      parent = uuid_of("legacy parent")

      for title <- ["legacy child", "linked legacy child"] do
        migrated = once[uuid_of(title)]
        assert MapSet.member?(migrated.links, {parent, "subtask_of"})
        assert is_binary(migrated.meta["subtask_link_migrated"])
        assert migrated.meta["parent_uuid"] == parent
      end

      # The kind-less link older memelex left is kept beside the typed one.
      assert MapSet.member?(once[uuid_of("linked legacy child")].links, {parent, ""})
      # A child of a deleted parent is left exactly as it was.
      assert once[uuid_of("orphan child")] == before[uuid_of("orphan child")]

      assert {:ok, 0} = TodoMe.Memex.TODOs.migrate_subtask_links()
      assert memex_snapshot() == once
    end
  end

  test "publishing is suppressed when nothing changed" do
    create_todo!(%{title: "stable"})
    revision = TodoStore.sync().revision

    TodoStore.set_filter(:all)
    TodoStore.set_sort(:default)
    assert TodoStore.sync().revision == revision
  end

  defp logs(todo), do: Enum.map(todo.history || [], &(&1[:log] || &1["log"]))

  defp uuid_of(title) do
    case Enum.find(TodoStore.sync().all, &(&1.title == title)) do
      nil -> nil
      todo -> todo.uuid
    end
  end

  # What storage holds, read straight from the memex, in comparable form.
  defp memex_snapshot do
    {:ok, all} = TodoMe.Memex.TODOs.fetch_all()

    Map.new(all, fn t ->
      {t.uuid,
       %{
         title: t.title,
         data: t.data,
         status: t.status,
         tags: MapSet.new(t.tags || []),
         meta: List.first(List.wrap(t.meta)) || %{},
         links: MapSet.new(t.links || [], &{&1.uuid, &1.kind})
       }}
    end)
  end

  defp stored_links(uuid) do
    {:ok, stored} = TodoMe.Memex.TODOs.get(uuid)
    MapSet.new(stored.links || [], &{&1.uuid, to_string(&1.kind)})
  end

  defp reload(uuid) do
    wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.uuid == uuid)) end)
  end

  defp count_fetch_alls(n) do
    receive do
      {:trace, _pid, :call, {TodoMe.Memex.TODOs, :fetch_all, []}} -> count_fetch_alls(n + 1)
    after
      200 -> n
    end
  end
end
