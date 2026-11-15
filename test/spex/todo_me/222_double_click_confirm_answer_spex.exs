defmodule TodoMe.DoubleClickConfirmAnswerSpex do
  @moduledoc """
  A double-click on a confirm's answer answers once and goes no further:
  the dialog closes under the pointer, and the second press is the
  double-click's tail, not a press on the list row the dialog covered.

  From QA B-332 (shift 20261017-070001, P2-03 pass 2, mouse only): the
  delete confirm's Delete and the complete confirm's Just this one closed
  their dialog on the first press, and the second press landed on the row
  behind it, which opened that TODO's details pane. Same family as B-224
  (a menubar row) and B-330/B-331 (the New TODO dialog's rows). Real
  presses 60 ms apart; asserted against the stores.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Old idea"
  @child "Sort the old idea's notes"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  defp double_click({x, y}) do
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
    Process.sleep(900)
  end

  spex "A double-clicked confirm answer opens nothing behind the dialog",
    description: "the answer holds the pointer; the list row it covered gets no press",
    tags: [:delete, :complete, :double_click, :mouse] do
    scenario "the delete confirm's Delete, double-clicked over the list" do
      given_ "the list with no pane open, and the delete confirm asking", context do
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.selected_uuid == nil))
        Process.sleep(300)
        before = length(AppReset.todos().all)
        # Setup, as spex 09 does: `x` asks about the cursor's TODO.
        TodoStore.set_cursor(AppReset.todo!("Cancelled thing").uuid)
        AppReset.todos()
        Keyboard.type("x")

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)),
               "x did not open the delete confirm"

        assert AppReset.wait_for_on_screen?([:confirm_delete_yes])
        Process.sleep(200)
        {:ok, Map.merge(context, %{before: before, point: screen_centre!(:confirm_delete_yes)})}
      end

      when_ "Delete is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "one TODO is gone and no TODO opened under the pointer", context do
        assert AppReset.wait_for_todos(&(length(&1.all) == context.before - 1)),
               "the Delete did not delete one TODO"

        view = AppReset.view()
        assert view.dialog == nil, "the confirm is still open"

        assert view.selected_uuid == nil,
               "the second press opened the TODO behind the dialog: #{inspect(view.selected_uuid)}"

        {:ok, context}
      end
    end

    scenario "the complete confirm's Just this one, double-clicked over the list" do
      given_ "\"#{@parent}\" with an open subtask, its checkbox pressed", context do
        AppReset.reset!()
        MemexSeeder.add_subtask_as_another_client!(@parent, @child)
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.selected_uuid == nil))
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_checkbox!(@parent)

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "the checkbox did not ask about the open subtask"

        assert AppReset.wait_for_on_screen?([:confirm_complete_one])
        Process.sleep(200)
        {:ok, Map.put(context, :point, screen_centre!(:confirm_complete_one))}
      end

      when_ "Just this one is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "only the parent is done and no TODO opened under the pointer", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @parent and &1.status == "done"))
               end),
               "Just this one did not complete #{inspect(@parent)}"

        assert AppReset.todo!(@child).status != "done", "the subtask was completed too"

        view = AppReset.view()
        assert view.dialog == nil, "the confirm is still open"

        assert view.selected_uuid == nil,
               "the second press opened the TODO behind the dialog: #{inspect(view.selected_uuid)}"

        {:ok, context}
      end
    end
  end
end
