defmodule TodoMe.SearchClearKeepsSubtaskPlaceSpex do
  @moduledoc """
  A search opens a shut parent down to a matching subtask. Clearing the
  search shuts that parent again, and a highlight left on the subtask goes
  up to its parent, as a caret shut does (B-186), not to the next row the
  search happened to draw after it.

  From QA B-205: with 300 TODOs the clear threw the highlight 140 rows
  down to an unrelated TODO, and scrolled there.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @first "Pack the cobalt crates"
  @second "Hire a cobalt guide"
  # Sorts after the parent and matches the same word: the row the clear
  # used to land on.
  @next_match "Read Widgex guide"
  @search_point {140, 26}
  @clear_search_point {288, 26}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Search clear keeps a subtask's place",
    description: "a hidden subtask's highlight goes to its parent when the search clears",
    tags: [:subtasks, :list, :search] do
    scenario "the × hides the highlighted subtask; the highlight goes to its parent" do
      given_ "a shut parent with two subtasks", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(parent.uuid, @first)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @first end))
        TodoStore.add_subtask(parent.uuid, @second)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @second end))
        TodoStore.set_expanded(parent.uuid, false)
        assert AppReset.wait_for_todos(&(@second not in titles(&1)))
        Process.sleep(300)
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "a search draws the subtask, which is opened and closed again", context do
        {x, y} = @search_point
        Probes.click(x, y)
        Process.sleep(200)
        Keyboard.type("guide")

        assert AppReset.wait_for_todos(&(titles(&1) == [@parent, @second, @next_match])),
               "the search did not draw the parent, its match, then #{@next_match}: " <>
                 inspect(titles(AppReset.todos()))

        assert AppReset.wait_for_text?(@second)
        Process.sleep(300)
        AppReset.click_todo!(@second)
        second = AppReset.todo!(@second)

        assert AppReset.wait_for_view(&(&1.selected_uuid == second.uuid)),
               "pressing the subtask's row did not open it"

        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid)), "Esc did not shut the pane"
        assert AppReset.todos().cursor == second.uuid
        {:ok, Map.put(context, :second, second)}
      end

      when_ "the search is cleared with its ×", context do
        Process.sleep(300)
        {x, y} = @clear_search_point
        Probes.click(x, y)

        assert AppReset.wait_for_todos(&(&1.search == "")),
               "the × did not clear the search"

        {:ok, context}
      end

      then_ "the parent is shut again and holds the highlight", context do
        assert AppReset.wait_for_todos(&(@second not in titles(&1))),
               "the parent the search opened stayed open"

        snap = AppReset.todos()
        landed = Enum.find(snap.all, &(&1.uuid == snap.cursor))

        assert snap.cursor == context.parent.uuid,
               "the highlight went to #{inspect(landed && landed.title)}, not #{@parent}"

        {:ok, context}
      end
    end
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)
end
