defmodule TodoMe.SubtaskTreeSpex do
  @moduledoc """
  The list is a tree: a parent's caret shows or hides its subtasks, drawn
  indented under it, and a search for a subtask shows it under its dimmed
  parent, which counts the subtasks the search left out.

  From QA B-165 (INBOX U-010): "I see 0/1 on the main task, but I cant
  "expand" it any way?"
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @first "Pack the cobalt crates"
  @second "Hire a cobalt guide"
  # The caret's slot, right of the checkbox: `TodoCard.row_left(0)` less its
  # 16 px, centred. The checkbox stays at x 16 at every depth.
  @caret_x 41
  @search_point {140, 82}
  @clear_search_point {288, 82}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Subtask tree",
    description: "carets, indent, a search under a dimmed parent",
    tags: [:subtasks, :list] do
    scenario "the caret hides and shows a parent's subtasks" do
      given_ "a parent with two subtasks, drawn open under it", context do
        AppReset.reset!()
        AppReset.reset_view!()
        # Subtasks follow the sort (Q-041), and `reset_view!` leaves Title
        # A-Z: Default keeps them in the order they are added.
        TodoStore.set_sort(:default)
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(parent.uuid, @first)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @first end))
        TodoStore.add_subtask(parent.uuid, @second)

        assert AppReset.wait_for_todos(fn snap ->
                 titles(snap) |> after_parent(2) == [@first, @second]
               end),
               "the new subtasks were not drawn under their parent: " <>
                 inspect(titles(AppReset.todos()))

        assert AppReset.wait_for_text?(@second)
        Process.sleep(300)
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "the parent's caret is pressed", context do
        press_caret!(@parent)

        assert AppReset.wait_for_todos(fn snap -> @first not in titles(snap) end),
               "the caret did not hide the subtasks: #{inspect(titles(AppReset.todos()))}"

        {:ok, context}
      end

      then_ "the subtasks are hidden, and the parent counts them all still", context do
        snap = AppReset.todos()
        assert @second not in titles(snap)
        assert Enum.find(snap.rows, &(&1.uuid == context.parent.uuid)).caret == :collapsed
        assert snap.match_count == length(snap.all)
        {:ok, context}
      end

      when_ "the caret is pressed again", context do
        Process.sleep(300)
        press_caret!(@parent)

        assert AppReset.wait_for_todos(fn snap ->
                 titles(snap) |> after_parent(2) == [@first, @second]
               end),
               "the caret did not show the subtasks again: #{inspect(titles(AppReset.todos()))}"

        {:ok, context}
      end

      then_ "they are one level in, and pressing one opens it", context do
        snap = AppReset.todos()
        first = Enum.find(snap.all, &(&1.title == @first))
        assert Enum.find(snap.rows, &(&1.uuid == first.uuid)).depth == 1
        assert AppReset.wait_for_text?(@first)
        Process.sleep(300)
        AppReset.click_todo!(@first)

        assert AppReset.wait_for_view(&(&1.selected_uuid == first.uuid)),
               "pressing the subtask's row did not open it"

        {:ok, context}
      end
    end

    scenario "a search for one subtask shows it under its dimmed parent" do
      when_ "the title of one subtask is typed into the search box", context do
        AppReset.reset_view!()
        # Subtasks follow the sort (Q-041), and `reset_view!` leaves Title
        # A-Z: Default keeps them in the order they are added.
        TodoStore.set_sort(:default)
        {x, y} = @search_point
        Probes.click(x, y)
        Process.sleep(200)
        Keyboard.type("crates")

        assert AppReset.wait_for_todos(&(&1.search == "crates")),
               "the search box did not take the typing"

        {:ok, context}
      end

      then_ "the parent is a dimmed row over the match, and says one is hidden", context do
        assert AppReset.wait_for_todos(&(titles(&1) == [@parent, @first])),
               "not the parent then the match: #{inspect(titles(AppReset.todos()))}"

        snap = AppReset.todos()
        [parent_row, child_row] = snap.rows
        assert parent_row.context? and parent_row.hidden == 1
        assert child_row.depth == 1
        assert snap.match_count == 1
        assert AppReset.wait_for_text?("1 subtask hidden")
        assert AppReset.wait_for_text?("1 matching \"crates\"")
        {:ok, context}
      end
    end

    # Q-036: "if both parent and subtasks have matches then show those, the
    # subtasks that dont match would be hidden with the "x subtasks hidden"
    # message on the parent (if we expand the parent, they become unhidden"
    scenario "a search matching a parent and one subtask opens it down to that one" do
      given_ "the parent is collapsed and the search box empty", context do
        AppReset.reset_view!()
        # Subtasks follow the sort (Q-041), and `reset_view!` leaves Title
        # A-Z: Default keeps them in the order they are added.
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.search == ""))

        if parent_row(AppReset.todos()).caret == :expanded do
          Process.sleep(300)
          press_caret!(@parent)
        end

        assert AppReset.wait_for_todos(&(parent_row(&1).caret == :collapsed)),
               "the parent did not start collapsed"

        {:ok, context}
      end

      when_ "words in the parent's and one subtask's title are searched", context do
        {x, y} = @search_point
        Probes.click(x, y)
        Process.sleep(200)
        Keyboard.type("the cobalt")

        assert AppReset.wait_for_todos(&(&1.search == "the cobalt")),
               "the search box did not take the typing"

        {:ok, context}
      end

      then_ "the parent opens to the matching subtask and says one is hidden", context do
        assert AppReset.wait_for_todos(&(titles(&1) == [@parent, @first])),
               "not the parent then its matching subtask: #{inspect(titles(AppReset.todos()))}"

        snap = AppReset.todos()
        parent = parent_row(snap)
        assert parent.caret == :expanded and parent.hidden == 1
        refute parent.context?, "the matching parent was dimmed"
        assert AppReset.wait_for_text?("1 subtask hidden")
        {:ok, context}
      end

      when_ "the parent's caret is pressed", context do
        Process.sleep(300)
        press_caret!(@parent)
        {:ok, context}
      end

      then_ "every subtask shows, the one the search missed dimmed", context do
        assert AppReset.wait_for_todos(&(titles(&1) == [@parent, @first, @second])),
               "the caret did not show the hidden subtask: " <>
                 inspect(titles(AppReset.todos()))

        snap = AppReset.todos()
        assert parent_row(snap).hidden == 0
        second = Enum.find(snap.all, &(&1.title == @second))
        assert Enum.find(snap.rows, &(&1.uuid == second.uuid)).context?
        assert AppReset.wait_for_no_text?("1 subtask hidden")
        {:ok, context}
      end

      when_ "the search is cleared with its ×", context do
        {x, y} = @clear_search_point
        Probes.click(x, y)

        assert AppReset.wait_for_todos(&(&1.search == "")),
               "the × did not clear the search"

        {:ok, context}
      end

      then_ "the parent stays open, as the caret left it", context do
        assert AppReset.wait_for_todos(fn snap ->
                 titles(snap) |> after_parent(2) == [@first, @second]
               end),
               "the parent did not stay open: #{inspect(titles(AppReset.todos()))}"

        assert parent_row(AppReset.todos()).caret == :expanded
        {:ok, context}
      end
    end
  end

  defp parent_row(snap) do
    parent = Enum.find(snap.all, &(&1.title == @parent))
    Enum.find(snap.rows, &(&1.uuid == parent.uuid))
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)

  defp after_parent(titles, n) do
    case Enum.find_index(titles, &(&1 == @parent)) do
      nil -> []
      at -> Enum.slice(titles, at + 1, n)
    end
  end

  defp press_caret!(title) do
    index = Enum.find_index(titles(AppReset.todos()), &(&1 == title))
    {_x, y} = AppReset.row_point(index)
    Probes.click(@caret_x, y)
  end
end
