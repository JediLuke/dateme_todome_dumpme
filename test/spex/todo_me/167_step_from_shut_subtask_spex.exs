defmodule TodoMe.StepFromShutSubtaskSpex do
  @moduledoc """
  With a subtask open in the details pane, pressing its parent's caret
  shuts the parent and keeps the pane: the cursor stays on the subtask, now
  hidden, and no row is highlighted (Q-027). `j` and `k` then step from
  where that subtask sits, just under its parent: `j` to the row after the
  parent, `k` onto the parent.

  From QA B-264: both keys jumped to the first row of the list, 140 rows
  up in a long one, and the pane swapped to that TODO.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}
  alias TodoMe.RadixCache.TodoStore

  # Neither the first row nor the last, so a jump to row 1 and a clamp to
  # the end are both told apart from the right answer.
  @parent "Write TodoMe spex"
  @first "Draft the caret spex"
  @second "Run the caret spex"
  # The caret's slot, right of the checkbox (spex 99).
  @caret_x 41

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Step from a subtask its parent's caret hid",
    description: "j/k from a shut-away open subtask step from under its parent",
    tags: [:subtasks, :list, :keyboard] do
    scenario "j goes to the row after the parent" do
      given_ "a subtask open in the pane, its parent then shut", context do
        {:ok, shut_under_parent!(context)}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the highlight is on the row after the parent", context do
        assert_cursor_on!(context.after_parent)
        {:ok, context}
      end
    end

    scenario "k goes onto the parent" do
      given_ "a subtask open in the pane, its parent then shut", context do
        {:ok, shut_under_parent!(context)}
      end

      when_ "k is pressed", context do
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the highlight is on the parent", context do
        assert_cursor_on!(@parent)
        {:ok, context}
      end
    end
  end

  defp shut_under_parent!(context) do
    AppReset.reset!()
    AppReset.reset_view!()
    # `reset!` keeps the sort, and under Title A-Z the parent is last.
    TodoStore.set_sort(:default)
    assert AppReset.wait_for_todos(&(&1.sort == :default))
    parent = AppReset.todo!(@parent)
    # Setup, not the gesture under test: spex 29 drives the subtask field.
    TodoStore.add_subtask(parent.uuid, @first)
    assert AppReset.wait_for_todos(&(@first in titles(&1)))
    TodoStore.add_subtask(parent.uuid, @second)
    assert AppReset.wait_for_todos(&(@second in titles(&1)))
    assert AppReset.wait_for_text?(@second)
    Process.sleep(300)

    AppReset.click_todo!(@second)
    second = AppReset.todo!(@second)

    assert AppReset.wait_for_view(&(&1.selected_uuid == second.uuid)),
           "pressing the subtask's row did not open it"

    titles = titles(AppReset.todos())
    index = Enum.find_index(titles, &(&1 == @parent))
    {_x, y} = AppReset.row_point(index)
    Probes.click(@caret_x, y)

    assert AppReset.wait_for_todos(&(@second not in titles(&1))),
           "the caret did not shut the parent: #{inspect(titles(AppReset.todos()))}"

    snap = AppReset.todos()
    assert snap.cursor == second.uuid, "the shut moved the cursor off the open subtask"
    shown = titles(snap)
    after_parent = Enum.at(shown, Enum.find_index(shown, &(&1 == @parent)) + 1)
    Process.sleep(300)
    Map.put(context, :after_parent, after_parent)
  end

  defp assert_cursor_on!(title) do
    target = AppReset.todo!(title)

    landed? = AppReset.wait_for_todos(&(&1.cursor == target.uuid))
    snap = AppReset.todos()
    landed = Enum.find(snap.all, &(&1.uuid == snap.cursor))

    assert landed?,
           "the highlight went to #{inspect(landed && landed.title)}, not #{title}"
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)
end
