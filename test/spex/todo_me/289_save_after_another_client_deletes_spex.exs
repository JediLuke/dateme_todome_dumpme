defmodule TodoMe.SaveAfterAnotherClientDeletesSpex do
  @moduledoc """
  Save in the details editor, after another client deleted the TODO being
  edited, says so, and keeps the editor up so the draft can be copied out.

  From QA B-400 (shift 20261018-102001): Save and Ctrl+S did nothing and
  said nothing, the editor stayed up, and Esc then dropped the draft.
  """
  use SexySpex

  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @gone "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Save on a TODO another client deleted mid-edit",
    description: "says the TODO was deleted elsewhere, and keeps the editor",
    tags: [:edit, :memex, :status] do
    scenario "the editor's Save, by mouse" do
      given_ "\"#{@gone}\" in the editor, then deleted by another client", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        AppReset.click_element_at!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?)
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == uuid))
               end)

        {:ok, context}
      end

      when_ "Save is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:save_todo)
        {:ok, context}
      end

      then_ "the status line says it was deleted elsewhere, and the editor stays", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: text} when is_binary(text), view.status_message) and
                   view.status_message.text =~ ~r/^"#{@gone}" was deleted elsewhere/
               end),
               "Save said nothing (status: #{inspect(ViewStore.sync().status_message)})"

        assert ViewStore.sync().editing?, "Save closed the editor and its draft"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
