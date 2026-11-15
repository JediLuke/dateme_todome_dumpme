defmodule TodoMe.DoubleClickOpensModalSpex do
  @moduledoc """
  A double-click on a button that opens a modal leaves the modal open.

  From QA B-154 (shift 20261014-154001): the first press of a double-click
  on New TODO (or on the details pane's Delete) opened the dialog, the
  second press landed on the scrim that had just unparked under the cursor,
  and the scrim closed it again. The dialog flashed and the button seemed to
  do nothing. A deliberate press outside, later, must still close it.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Made after a double-click"
  @target "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-click on a button that opens a modal leaves it open",
    description: "the second press of the double-click does not dismiss what the first opened",
    tags: [:new_todo, :delete, :mouse] do
    scenario "New TODO, double-clicked" do
      given_ "the bare list", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the toolbar's New TODO is double-clicked", context do
        double_click!(:new_todo)
        {:ok, context}
      end

      then_ "the dialog is still open, and a typed title creates the TODO", context do
        Process.sleep(600)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "the New TODO dialog closed again: #{inspect(view_summary())}"

        Keyboard.type(@title)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "typing a title and Enter after the double-click created nothing"

        {:ok, context}
      end
    end

    scenario "the details pane's Delete, double-clicked, then a deliberate press outside" do
      given_ "a TODO open in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        todo = AppReset.todo!(@target)
        AppReset.click_todo!(@target)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"
        Process.sleep(400)
        {:ok, Map.put(context, :todo, todo)}
      end

      when_ "the pane's Delete is double-clicked", context do
        double_click!(:delete_todo)
        {:ok, context}
      end

      then_ "the confirm is still open, asking about that TODO", context do
        Process.sleep(600)

        assert AppReset.wait_for_view(
                 &(&1.dialog == :confirm_delete and &1.selected_uuid == context.todo.uuid)
               ),
               "the delete confirm closed again: #{inspect(view_summary())}"

        {:ok, context}
      end

      when_ "a press lands outside the panel, well after the double-click", context do
        Process.sleep(400)
        Probes.click(60, 900)
        {:ok, context}
      end

      then_ "it closes the confirm, and nothing was deleted", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)),
               "a deliberate press outside no longer closes the confirm"

        assert Enum.any?(TodoStore.sync().all, &(&1.uuid == context.todo.uuid))
        {:ok, context}
      end
    end
  end

  # Two real presses at the same point, 60 ms apart: a person's double-click.
  defp double_click!(id) do
    {x, y} = AppReset.click_element_at!(id)
    Process.sleep(60)
    Probes.click(x, y)
  end

  defp view_summary do
    Map.take(ViewStore.sync(), [:dialog, :focus, :dialog_target, :selected_uuid])
  end
end
