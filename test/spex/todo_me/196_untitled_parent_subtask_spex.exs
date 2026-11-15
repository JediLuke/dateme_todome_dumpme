defmodule TodoMe.UntitledParentSubtaskSpex do
  @moduledoc """
  A TODO another memex client saved with no title is "Untitled" when the
  New TODO dialog makes a subtask of it: the dialog's "↳ parent" line and
  the status line that says what Create did both name it.

  From QA B-297: the heading read "New subtask ↳" with no name after it,
  and the status line said `Created "X"`, dropping "as a subtask of".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Old idea"
  @child "Ask about the old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A subtask of an untitled TODO",
    description: "the dialog and the status line call the parent \"Untitled\"",
    tags: [:subtasks, :new_todo, :status_line] do
    scenario "New subtask… on an untitled TODO" do
      given_ "an untitled TODO's details pane is open", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@parent).uuid
        # Setup, not the gesture under test: another client's write.
        MemexSeeder.untitle_as_another_client!(@parent)
        assert AppReset.wait_for_text?("Untitled")
        Process.sleep(300)
        AppReset.click_todo!(nil)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "New subtask… is pressed and a title typed", context do
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(300)
        AppReset.click_element_at!(:new_subtask)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the dialog did not open"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(200)
        Keyboard.type(@child)
        {:ok, context}
      end

      then_ "the dialog names the parent \"Untitled\"", context do
        assert AppReset.wait_for_text?("↳ Untitled"),
               "the dialog's parent line does not say Untitled"

        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the child is stored under it, and the status line says so", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child and subtask_of(&1) == context.uuid))
               end),
               "no child of the untitled TODO was created"

        expected = ~s(Created "#{@child}" as a subtask of "Untitled")

        assert AppReset.wait_for_view(&match?(%{text: ^expected}, &1.status_message)),
               "the status line says #{inspect(AppReset.view().status_message)}"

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
