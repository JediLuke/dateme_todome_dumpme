defmodule TodoMe.UntitledConfirmMessagesSpex do
  @moduledoc """
  A TODO another memex client saved with no title is "Untitled" everywhere
  TodoMe names it: its row, its pane, the delete confirm's question, and the
  status line that says what the confirm did.

  From QA B-295: the confirm asked about "Untitled", then the status line
  said `Deleted ""`.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @renamed "Cancelled thing"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "An untitled TODO's confirm messages",
    description: "the status line names it as the confirm did",
    tags: [:delete, :status_line] do
    scenario "deleting an untitled TODO says which one went" do
      given_ "a TODO another client left without a title", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@renamed).uuid
        # Setup, not the gesture under test: another client's write.
        MemexSeeder.untitle_as_another_client!(@renamed)
        assert AppReset.wait_for_text?("Untitled")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "its row is clicked, `x` pressed, and the confirm's Delete pressed", context do
        AppReset.click_todo!(nil)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid))
        Process.sleep(300)
        Keyboard.type("x")
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete))
        assert AppReset.wait_for_on_screen?([:confirm_delete_yes]), "the confirm is not on screen"
        Process.sleep(300)
        Probes.click_element("confirm_delete_yes")
        {:ok, context}
      end

      then_ "it is gone, and the status line names it \"Untitled\"", context do
        assert AppReset.wait_for_todos(
                 &(not Enum.any?(&1.all, fn t -> t.uuid == context.uuid end))
               ),
               "the TODO was not deleted"

        assert AppReset.wait_for_view(
                 &match?(%{text: ~s(Deleted "Untitled")}, &1.status_message)
               ),
               "the status line says #{inspect(AppReset.view().status_message)}"

        {:ok, context}
      end
    end
  end
end
