defmodule TodoMe.RadixCache.TodoStoreTest do
  @moduledoc """
  The collection store's action vocabulary, against a throwaway memex.
  """
  use TodoMe.TestHelpers.MemexCase, async: false

  alias TodoMe.Core.Cursor

  setup do
    clear_todos!()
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

    test "keeps its place when the TODO under it leaves the list" do
      TodoStore.set_cursor(uuid_of("b"))
      TodoStore.set_filter(:active)
      TodoStore.toggle_complete(uuid_of("b"))
      TodoStore.sync()

      # "b" completed out of the active filter; the cursor takes its row,
      # which is now "c" — not back to the top.
      assert TodoStore.sync().cursor == uuid_of("c")
    end

    test "is nil when nothing is visible" do
      TodoStore.set_search("nothing matches this")
      snapshot = TodoStore.sync()
      assert snapshot.visible == []
      assert snapshot.cursor == nil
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

  test "publishing is suppressed when nothing changed" do
    create_todo!(%{title: "stable"})
    revision = TodoStore.sync().revision

    TodoStore.set_filter(:all)
    TodoStore.set_sort(:default)
    assert TodoStore.sync().revision == revision
  end

  defp uuid_of(title) do
    Enum.find(TodoStore.sync().all, &(&1.title == title)).uuid
  end

  defp reload(uuid) do
    wait_until(fn -> Enum.find(TodoStore.sync().all, &(&1.uuid == uuid)) end)
  end
end
