defmodule TodoMe.DoubleClickCaretSpex do
  @moduledoc """
  A double-click on a list caret opens the parent, as a click does.

  From QA B-225 (shift 20261015-154001): both presses of the double-click
  toggled, so the parent opened and at once shut again and the caret seemed
  dead. B-223's family (a double-click that undoes itself). Real presses
  60 ms apart; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @parent "Plan the cobalt expedition"
  @first "Pack the cobalt crates"
  @second "Hire a cobalt guide"
  # The caret's slot, as spex 99 has it.
  @caret_x 41

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-clicked caret is one click",
    description: "the second press does not shut what the first opened",
    tags: [:list, :subtasks, :mouse] do
    scenario "a shut parent, double-clicked, is open" do
      given_ "a parent with two subtasks, shut", context do
        seed_shut_parent!()
        {:ok, context}
      end

      when_ "its caret is double-clicked", context do
        {x, y} = caret_point()
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the parent is open with its subtasks under it", context do
        assert AppReset.wait_for_todos(&(parent_row(&1).caret == :expanded)),
               "the second press shut the parent again: " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title))

        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "a press a moment later still shuts it" do
      given_ "a parent with two subtasks, shut", context do
        seed_shut_parent!()
        {:ok, context}
      end

      when_ "its caret is clicked, then clicked again 700 ms later", context do
        {x, y} = caret_point()
        Probes.click(x, y)
        assert AppReset.wait_for_todos(&(parent_row(&1).caret == :expanded))
        Process.sleep(700)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the parent is shut", context do
        assert AppReset.wait_for_todos(&(parent_row(&1).caret == :collapsed)),
               "a deliberate second click was ignored"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field and
  # spex 99 the caret's single press.
  defp seed_shut_parent! do
    AppReset.reset!()
    AppReset.reset_view!()
    parent = AppReset.todo!(@parent)
    TodoStore.add_subtask(parent.uuid, @first)
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @first end))
    TodoStore.add_subtask(parent.uuid, @second)
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @second end))
    TodoStore.set_expanded(parent.uuid, false)
    assert AppReset.wait_for_todos(&(parent_row(&1).caret == :collapsed))
    Process.sleep(300)
  end

  defp parent_row(snap) do
    parent = Enum.find(snap.all, &(&1.title == @parent))
    Enum.find(snap.rows, &(&1.uuid == parent.uuid))
  end

  defp caret_point do
    titles = Enum.map(AppReset.todos().visible, & &1.title)
    {_x, y} = AppReset.row_point(Enum.find_index(titles, &(&1 == @parent)))
    {@caret_x, y}
  end
end
