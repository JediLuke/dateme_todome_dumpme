defmodule TodoMe.ClimbFromShutSubtaskSpex do
  @moduledoc """
  With a subtask open in the details pane, pressing its parent's caret
  shuts the parent and keeps the pane: the cursor stays on the subtask, now
  hidden (Q-027). `←` (or `h`) on a subtask climbs to its parent, as in a
  file tree, so from there it lands on the shut parent and opens it, the
  row `k` reaches (spex 167).

  From QA B-265: both keys did nothing, because the climb looked for the
  cursor's drawn row and a hidden subtask has none.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}
  alias TodoMe.RadixCache.TodoStore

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

  spex "Climb from a subtask its parent's caret hid",
    description: "← and h from a shut-away open subtask land on its parent",
    tags: [:subtasks, :list, :keyboard] do
    scenario "← climbs onto the parent" do
      given_ "a subtask open in the pane, its parent then shut", context do
        {:ok, shut_under_parent!(context)}
      end

      when_ "← is pressed", context do
        Keyboard.chord(:key_left)
        {:ok, context}
      end

      then_ "the highlight and the pane are on the parent", context do
        assert_on_parent!()
        {:ok, context}
      end
    end

    scenario "h climbs onto the parent" do
      given_ "a subtask open in the pane, its parent then shut", context do
        {:ok, shut_under_parent!(context)}
      end

      when_ "h is typed", context do
        Keyboard.type("h")
        {:ok, context}
      end

      then_ "the highlight and the pane are on the parent", context do
        assert_on_parent!()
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

    assert AppReset.todos().cursor == second.uuid,
           "the shut moved the cursor off the open subtask"

    Process.sleep(300)
    context
  end

  defp assert_on_parent! do
    parent = AppReset.todo!(@parent)

    landed? = AppReset.wait_for_todos(&(&1.cursor == parent.uuid))
    snap = AppReset.todos()
    landed = Enum.find(snap.all, &(&1.uuid == snap.cursor))

    assert landed?,
           "the highlight stayed on #{inspect(landed && landed.title)}, not #{@parent}"

    assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid)),
           "the highlight moved but the pane did not follow it to the parent"
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)
end
