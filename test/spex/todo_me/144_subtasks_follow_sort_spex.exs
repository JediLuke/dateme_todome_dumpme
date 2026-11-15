defmodule TodoMe.SubtasksFollowSortSpex do
  @moduledoc """
  QA Q-041 (shift 20261015-204001): under Title A-Z a parent opened to its
  subtasks in the order they were added, so a list headed "Title A-Z" read
  as unsorted below its top level.

  The user's answer: subtasks follow the chosen sort, each level on its own,
  a parent placed by its own fields, never its children's, and creation
  order breaking ties. Default stays creation order.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @parent "Plan the cobalt expedition"
  # Added in this order, which is neither A-Z nor Z-A.
  @kids ["Hire a cobalt guide", "Pack the cobalt crates", "Book the cobalt ferry"]
  # Indices in the toolbar's Sort box (`tools_bar.ex`).
  @title_asc 6
  @title_desc 7

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    :ok
  end

  spex "Subtasks follow the Sort box",
    description: "each level sorted on its own; Default keeps creation order",
    tags: [:subtasks, :list, :sort, :mouse] do
    scenario "Title A-Z, then Z-A, reorder a parent's subtasks under it" do
      given_ "a parent with three subtasks, open under it in creation order", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        parent = AppReset.todo!(@parent)

        # Setup, not the gesture under test: spex 29 drives the subtask field.
        for kid <- @kids do
          TodoStore.add_subtask(parent.uuid, kid)
          assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == kid end))
        end

        assert AppReset.wait_for_todos(&(under_parent(&1) == @kids)),
               "the subtasks were not drawn under their parent in creation order: " <>
                 inspect(under_parent(AppReset.todos()))

        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "Title A-Z is picked from the Sort box", context do
        AppReset.choose_option!(:sort_select, @title_asc)

        assert AppReset.wait_for_todos(&(&1.sort == :title_asc)),
               "the Sort box did not pick Title A-Z"

        {:ok, context}
      end

      then_ "the subtasks are A-Z under their parent, one level in", context do
        snap = AppReset.todos()

        assert under_parent(snap) == Enum.sort(@kids),
               "the subtasks are not A-Z: #{inspect(under_parent(snap))}"

        assert Enum.all?(kid_rows(snap), &(&1.depth == 1))
        {:ok, context}
      end

      when_ "Title Z-A is picked from the Sort box", context do
        # The last pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.choose_option!(:sort_select, @title_desc)

        assert AppReset.wait_for_todos(&(&1.sort == :title_desc)),
               "the Sort box did not pick Title Z-A"

        {:ok, context}
      end

      then_ "the subtasks are Z-A under their parent", context do
        snap = AppReset.todos()

        assert under_parent(snap) == Enum.sort(@kids, :desc),
               "the subtasks are not Z-A: #{inspect(under_parent(snap))}"

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end
  end

  # The titles of the drawn rows just below the parent, as many as it has.
  defp under_parent(snap) do
    titles = Enum.map(snap.visible, & &1.title)

    case Enum.find_index(titles, &(&1 == @parent)) do
      nil -> []
      at -> Enum.slice(titles, at + 1, length(@kids))
    end
  end

  defp kid_rows(snap), do: Enum.filter(snap.rows, &(title_of(snap, &1.uuid) in @kids))

  defp title_of(snap, uuid), do: Enum.find_value(snap.all, &(&1.uuid == uuid && &1.title))
end
