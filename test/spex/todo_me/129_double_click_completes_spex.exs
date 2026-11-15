defmodule TodoMe.DoubleClickCompletesSpex do
  @moduledoc """
  A double-click on the details pane's Complete, or on a list row's
  checkbox, completes the TODO once, as a click does.

  From QA B-223 (shift 20261015-151001): both presses of the double-click
  acted, so the TODO was completed and at once reopened. Nothing changed on
  screen, nothing was said, and the history gained two status lines. The
  same family as B-154/B-156 (a double-click that undoes itself). Real
  presses 60 ms apart; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @in_pane "Old idea"
  @in_list "Write TodoMe spex"
  @check_x 16
  @parent "Plan the cobalt expedition"
  @child "Pack the cobalt crates"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp status(title), do: AppReset.todo!(title).status

  defp logs(title), do: Enum.map(AppReset.todo!(title).history, & &1.log)

  # The first subtask row's checkbox, from the pane's layout as spex 29 has
  # it: tuple ids cannot go through `click_element`.
  defp first_subtask_check do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    top = h - 108 - 26 - 330 + 10
    {w / 2 + 24 + 7, 108 + top + 13}
  end

  # Two real presses at the same point, 60 ms apart: a person's double-click.
  defp double_click!(x, y) do
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
  end

  spex "A double-click on a complete control completes once",
    description: "the second press of the double-click does not reopen the TODO",
    tags: [:complete, :mouse] do
    scenario "the details pane's Complete, double-clicked" do
      given_ "an open TODO in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        todo = AppReset.todo!(@in_pane)
        AppReset.click_todo!(@in_pane)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_on_screen?([:complete_todo]), "the pane has no Complete"
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Complete is double-clicked", context do
        {x, y} = AppReset.click_element_at!(:complete_todo)
        Process.sleep(60)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the TODO is done, with one status line", context do
        Process.sleep(700)
        assert status(@in_pane) == "done", "reopened again: #{inspect(logs(@in_pane))}"
        assert Enum.count(logs(@in_pane), &(&1 =~ "Status:")) == 1, inspect(logs(@in_pane))
        {:ok, context}
      end
    end

    scenario "a list row's checkbox, double-clicked" do
      given_ "the bare list", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        assert status(@in_list) != "done"
        {:ok, context}
      end

      when_ "the row's checkbox is double-clicked", context do
        index = Enum.find_index(AppReset.todos().visible, &(&1.title == @in_list))
        {_x, y} = AppReset.row_point(index)
        double_click!(@check_x, y)
        {:ok, context}
      end

      then_ "the TODO is done, with one status line", context do
        Process.sleep(700)
        assert status(@in_list) == "done", "reopened again: #{inspect(logs(@in_list))}"
        assert Enum.count(logs(@in_list), &(&1 =~ "Status:")) == 1, inspect(logs(@in_list))
        {:ok, context}
      end
    end

    scenario "a subtask row's check in its parent's pane, double-clicked" do
      given_ "a parent with one subtask, open in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        parent = AppReset.todo!(@parent)
        TodoStore.add_subtask(parent.uuid, @child)

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @child end)),
               "the subtask was never added"

        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        assert AppReset.wait_for_text?(@child), "the pane lists no subtask"
        Process.sleep(400)
        {:ok, context}
      end

      when_ "the subtask's check is double-clicked", context do
        {x, y} = first_subtask_check()
        double_click!(x, y)
        {:ok, context}
      end

      then_ "the subtask is done, with one status line", context do
        Process.sleep(700)
        assert status(@child) == "done", "reopened again: #{inspect(logs(@child))}"
        assert Enum.count(logs(@child), &(&1 =~ "Status:")) == 1, inspect(logs(@child))
        {:ok, context}
      end
    end
  end
end
