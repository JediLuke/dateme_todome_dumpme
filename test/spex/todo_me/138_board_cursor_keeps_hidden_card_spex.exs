defmodule TodoMe.BoardCursorKeepsHiddenCardSpex do
  @moduledoc """
  The board's cursor stays on a card the list's filter hides.

  From QA B-238 (shift 20261015-190001): the board draws every TODO, but
  the store re-resolved the cursor against the list's filtered rows after
  every write. With "water" in the search box, `l` put the cursor on "Read
  Widgex guide" in Blocked and `>` moved that card to Done, and the
  highlight jumped back to "Water the plants", the one TODO the list
  showed. A second `>` would have moved the wrong card.

  Back on the list with the cursor still on that hidden card, no row was
  highlighted, yet Enter opened the hidden TODO; leaving the board now
  brings the cursor back to a list row.

  Since Merlinex M-397 (TodoMe T-143) a search narrows the board as well,
  so the card a search hides is gone from the board too; the Filter box
  still narrows only the list, and is what hides the card here ("Top
  priority", one: only "Water the plants").

  Real `l`, `>`, `<`, Tab and Enter keystrokes; the cursor, status and open
  TODO are read from the stores.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  defp cursor_title do
    todos = AppReset.todos()
    Enum.find_value(todos.all, &(&1.uuid == todos.cursor && &1.title))
  end

  defp press!(key) do
    Keyboard.type(key)
    Process.sleep(500)
  end

  spex "The board's cursor keeps a card the list hides",
    description: "a write on a filtered-away card leaves the highlight on it",
    tags: [:kanban, :keyboard] do
    scenario "> on a card outside the filter" do
      given_ "the board, with a filter that leaves only \"Water the plants\" in the list",
             context do
        AppReset.reset!()
        TodoStore.set_filter({:top_priority, 1})
        assert AppReset.wait_for_todos(&(length(&1.visible) == 1))
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        {:ok, context}
      end

      when_ "l moves the cursor to Blocked", context do
        press!("l")
        {:ok, context}
      end

      then_ "the cursor is on \"Read Widgex guide\", which the list does not show", context do
        assert AppReset.wait_for_todos(fn _ -> cursor_title() == "Read Widgex guide" end),
               "the cursor is on #{inspect(cursor_title())}"

        {:ok, context}
      end

      when_ "> moves the card to Done", context do
        press!(">")
        {:ok, context}
      end

      then_ "the card is done, and the cursor is still on it", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Read Widgex guide" and &1.status == "done"))
               end)

        Process.sleep(300)

        assert cursor_title() == "Read Widgex guide",
               "the cursor jumped to #{inspect(cursor_title())}"

        {:ok, context}
      end

      when_ "< moves it back", context do
        press!("<")
        {:ok, context}
      end

      then_ "the same card went back to Blocked, and nothing else moved", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == "Read Widgex guide" and &1.status == "blocked")
                 )
               end)

        water = AppReset.todo!("Water the plants")
        assert water.status == "in_progress"
        assert cursor_title() == "Read Widgex guide"
        {:ok, context}
      end

      when_ "Tab goes back to the list and Enter is pressed", context do
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(&(&1.mode == :list))
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "Enter opens the list's one row, not the card the list hides", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid != nil))
        water = AppReset.todo!("Water the plants")

        assert AppReset.view().selected_uuid == water.uuid,
               "Enter opened #{inspect(cursor_title())}, which the list does not show"

        {:ok, context}
      end
    end
  end
end
