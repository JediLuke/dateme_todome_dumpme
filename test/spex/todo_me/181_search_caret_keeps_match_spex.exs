defmodule TodoMe.SearchCaretKeepsMatchSpex do
  @moduledoc """
  Shutting a parent's caret during a search leaves the highlight on a match
  the search still draws.

  From QA B-281 (shift 20261016-121001, C-09 pass 2): "Root parent" →
  "Mid child" → "Deep grandkid zebra" and "Deep other". Searching "zebra"
  drew the grandkid under its two dimmed parents with the highlight on it.
  Pressing Mid child's caret showed "Deep other" too (Q-036); pressing it
  again dropped "Deep other", and the highlight jumped onto "Mid child", a
  dimmed parent the search does not match, though the grandkid was still
  drawn. Enter then opened the non-match (B-249's rule broken by B-186's).

  The search is typed into the bar and the carets pressed with the mouse;
  the rows and the highlight are read from the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  # The caret's slot at depth 0 (spex 99); each level indents it 20 px.
  @caret_x 41
  @indent 20

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A caret shut during a search keeps the highlight on the match",
    description: "the match is still drawn, so the highlight has no reason to move",
    tags: [:list, :search, :subtasks] do
    scenario "the middle parent's caret pressed open, then shut" do
      given_ "a three-level tree, searched down to its grandchild", context do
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

        assert highlighted() == "Deep grandkid zebra"
        {:ok, context}
      end

      when_ "Mid child's caret is pressed open", context do
        press_caret!("Mid child", 1)
        {:ok, context}
      end

      then_ "its other subtask shows, and the highlight stays on the match", context do
        assert AppReset.wait_for_todos(&("Deep other" in titles(&1))),
               "the caret did not open: #{inspect(titles(AppReset.todos()))}"

        assert highlighted() == "Deep grandkid zebra"
        {:ok, context}
      end

      when_ "the same caret is pressed again", context do
        # Past the caret's double-click hold (QA B-225).
        Process.sleep(700)
        press_caret!("Mid child", 1)
        {:ok, context}
      end

      then_ "the other subtask goes, and the highlight is still on the match", context do
        assert AppReset.wait_for_todos(&("Deep other" not in titles(&1))),
               "the caret did not shut: #{inspect(titles(AppReset.todos()))}"

        assert "Deep grandkid zebra" in titles(AppReset.todos())

        assert highlighted() == "Deep grandkid zebra",
               "the highlight went to #{inspect(highlighted())}, a parent the search " <>
                 "does not match, while the match is still drawn"

        {:ok, context}
      end
    end
  end

  defp titles(todos), do: Enum.map(todos.visible, & &1.title)

  defp highlighted do
    todos = AppReset.todos()
    Enum.find_value(todos.all, &(&1.uuid == todos.cursor && &1.title))
  end

  defp uuid_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).uuid

  defp press_caret!(title, depth) do
    index = Enum.find_index(titles(AppReset.todos()), &(&1 == title))
    {_x, y} = AppReset.row_point(index)
    Probes.click(@caret_x + depth * @indent, y)
  end
end
