defmodule TodoMe.SearchClimbPastContextSpex do
  @moduledoc """
  During a search, `←` climbs from a match up through its dimmed parents to
  the top of the branch, one level a press, as it does with no search.

  From QA B-290 (shift 20261016-172001, P2-09): "Root parent" → "Mid child"
  → "Deep grandkid zebra". Searching "zebra" draws the grandkid under its
  two dimmed parents. With the keyboard back on the list (Esc), `←` on the
  grandkid climbed to "Mid child"; a second `←` did nothing, so "Root
  parent" was out of `←`'s reach. A parent a search holds open can't shut
  (Q-036), and `←` only tried to shut it.

  The search is typed into the bar and the keys are real key presses; the
  highlight is read from the store.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "← climbs past a parent a search holds open",
    description: "each ← during a search lands one level higher",
    tags: [:list, :search, :subtasks, :keyboard] do
    scenario "from a depth-2 match to the root" do
      given_ "a three-level tree, searched down to its grandchild, keys on the list",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.create_todo(%{title: "Root parent"})
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == "Root parent" end))
        TodoStore.add_subtask(uuid_of("Root parent"), "Mid child")
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == "Mid child" end))
        TodoStore.add_subtask(uuid_of("Mid child"), "Deep grandkid zebra")
        TodoStore.add_subtask(uuid_of("Mid child"), "Deep other")
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == "Deep other" end))

        AppReset.focus_field!(:search_field)
        Keyboard.type("zebra")

        assert AppReset.wait_for_todos(
                 &(titles(&1) == ["Root parent", "Mid child", "Deep grandkid zebra"])
               ),
               "the search drew #{inspect(titles(AppReset.todos()))}"

        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.focus == :list)), "Esc left the keys in the bar"
        assert highlighted() == "Deep grandkid zebra"
        {:ok, context}
      end

      when_ "← is pressed", context do
        Keyboard.chord(:key_left)
        {:ok, context}
      end

      then_ "the highlight is on the middle parent", context do
        assert AppReset.wait_for_todos(&(highlighted(&1) == "Mid child")),
               "the first ← left the highlight on #{inspect(highlighted())}"

        {:ok, context}
      end

      when_ "← is pressed again", context do
        Keyboard.chord(:key_left)
        {:ok, context}
      end

      then_ "the highlight is on the root, and the search still draws the match", context do
        assert AppReset.wait_for_todos(&(highlighted(&1) == "Root parent")),
               "the second ← left the highlight on #{inspect(highlighted())}, " <>
                 "a parent the search holds open"

        assert titles(AppReset.todos()) == ["Root parent", "Mid child", "Deep grandkid zebra"]
        {:ok, context}
      end

      # QA B-299: a parent the search holds open draws ▾ over "1 subtask
      # hidden"; a press on its caret shows the miss, `→` did nothing.
      when_ "j steps onto the middle parent and → is pressed", context do
        Keyboard.chord(:key_j)
        assert AppReset.wait_for_todos(&(highlighted(&1) == "Mid child"))
        Keyboard.chord(:key_right)
        {:ok, context}
      end

      then_ "its hidden subtask is drawn, and the highlight stays", context do
        assert AppReset.wait_for_todos(&("Deep other" in titles(&1))),
               "→ on a parent the search holds open drew #{inspect(titles(AppReset.todos()))}"

        assert highlighted() == "Mid child"
        {:ok, context}
      end

      when_ "← is pressed", context do
        Keyboard.chord(:key_left)
        {:ok, context}
      end

      then_ "the search draws the match alone again", context do
        assert AppReset.wait_for_todos(
                 &(titles(&1) == ["Root parent", "Mid child", "Deep grandkid zebra"])
               ),
               "← left #{inspect(titles(AppReset.todos()))}"

        assert highlighted() == "Mid child"
        {:ok, context}
      end
    end
  end

  defp titles(todos), do: Enum.map(todos.visible, & &1.title)

  defp highlighted(todos \\ AppReset.todos()),
    do: Enum.find_value(todos.all, &(&1.uuid == todos.cursor && &1.title))

  defp uuid_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).uuid
end
