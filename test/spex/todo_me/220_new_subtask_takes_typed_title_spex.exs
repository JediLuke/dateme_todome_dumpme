defmodule TodoMe.NewSubtaskTakesTypedTitleSpex do
  @moduledoc """
  A title half-typed in the pane's "+ add a subtask…" field goes with a
  press on **New subtask…** beside it: the dialog opens with it as the
  title, and the field is emptied, so nothing is left behind to hold the
  pane as "editing in progress".

  QA B-329: the dialog opened with an empty title, the typed text stayed in
  the field, and after the subtask was made through the dialog a click on
  another row said "Unable to switch TODO: editing in progress" until the
  field was emptied by keyboard.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Write TodoMe spex"
  @child "Draft the spex list"
  @other "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "New subtask… takes the title typed beside it",
    description: "the subtask field's text moves into the New subtask dialog",
    tags: [:subtasks, :details, :create, :mouse] do
    scenario "type in the field, press New subtask…, press Create" do
      given_ "the parent's pane is open and a title is typed in its subtask field", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid)),
               "clicking the parent's row did not open it"

        assert AppReset.wait_for_on_screen?([:subtask_field, :new_subtask]),
               "the pane is not drawn"

        Process.sleep(300)
        AppReset.click_element_at!(:subtask_field)

        assert AppReset.wait_for_view(&(&1.focus == :subtask)),
               "the subtask field did not take the keyboard"

        Process.sleep(200)
        Keyboard.type(@child)

        assert AppReset.wait_for_view(&(&1.pane_unsaved? == true)),
               "the typed title never reached the field"

        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "New subtask… is pressed", context do
        Process.sleep(200)
        AppReset.click_element_at!(:new_subtask)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New subtask… did not open the dialog"

        {:ok, context}
      end

      then_ "the field beside it is emptied", context do
        assert AppReset.wait_for_view(&(&1.pane_unsaved? == false)),
               "the subtask field still holds the typed title behind the dialog"

        {:ok, context}
      end

      when_ "Create is pressed without typing again", context do
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds the typed title as the parent's subtask", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @child and subtask_of(&1) == context.parent.uuid)
                 )
               end),
               "no subtask #{inspect(@child)} under #{inspect(@parent)}: the dialog did not take the typed title"

        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the dialog stayed open"
        {:ok, context}
      end

      when_ "another row is clicked", context do
        other = AppReset.todo!(@other)
        Process.sleep(300)
        AppReset.click_todo!(@other)
        {:ok, Map.put(context, :other, other)}
      end

      then_ "it opens: nothing is left half-typed", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.other.uuid)),
               "the switch was refused: the pane still counts a half-typed subtask"

        {:ok, context}
      end
    end
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end
end
