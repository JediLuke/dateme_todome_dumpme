defmodule TodoMe.ConfirmAfterAnotherClientDeletesSpex do
  @moduledoc """
  A complete or delete confirm answered after another memex client deleted
  its TODO writes nothing to the deleted record, and the status line says
  the TODO went instead of claiming the answer happened.

  From QA B-397 (shift 20261018-092001): both confirms read their target
  once, when they open, and wrote on that uuid when answered. Complete
  anyway set Done and logged `Status: In progress → Done` on a soft-deleted
  tidbit, saying `Completed "Water the plants"` for a TODO in no view.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @waiting "Water the plants"
  @blocker "Plan the cobalt expedition"
  @old "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp logs(tidbit),
    do: Enum.map(tidbit.history || [], &(Map.get(&1, :log) || Map.get(&1, "log")))

  defp gone_said?(title) do
    AppReset.wait_for_view(fn view ->
      match?(%{text: text} when is_binary(text), view.status_message) and
        view.status_message.text =~ ~r/^"#{title}" was deleted elsewhere/ and
        is_nil(view.dialog)
    end)
  end

  spex "A confirm whose TODO another client deleted",
    description: "its answer writes nothing and says the TODO went",
    tags: [:complete, :delete, :memex, :mouse] do
    scenario "Complete anyway, pressed after another client deleted the TODO" do
      given_ "\"#{@waiting}\" waits on an open TODO, and its checkbox asked", context do
        AppReset.reset!()
        MemexSeeder.add_blocker_as_another_client!(@waiting, @blocker)
        uuid = AppReset.todo!(@waiting).uuid
        Process.sleep(300)
        AppReset.click_checkbox!(@waiting)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)), "the tick did not ask"
        assert AppReset.wait_for_text?("Complete anyway")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client deletes it, and Complete anyway is pressed", context do
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@waiting)
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "the record is untouched and the status line says it was deleted", context do
        assert gone_said?(@waiting),
               "no status line said the TODO had gone (status: " <>
                 "#{inspect(ViewStore.sync().status_message)}, dialog: " <>
                 "#{inspect(ViewStore.sync().dialog)})"

        Process.sleep(500)
        stored = MemexSeeder.stored_as_another_client!(context.uuid)
        assert stored.deleted? == true

        assert to_string(stored.status) == "in_progress",
               "the answer wrote to the deleted TODO: status #{inspect(stored.status)}, " <>
                 "history #{inspect(logs(stored))}"

        {:ok, context}
      end
    end

    scenario "Delete, pressed after another client deleted the TODO" do
      given_ "\"#{@old}\" open in the pane, its delete confirm asking", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@old).uuid
        AppReset.click_todo!(@old)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:delete_todo]), "the pane's Delete is not on screen"
        Process.sleep(300)
        Probes.click_element("delete_todo")
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"
        assert AppReset.wait_for_on_screen?([:confirm_delete_yes])
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client deletes it, and the confirm's Delete is pressed", context do
        MemexSeeder.delete_prefixed_as_another_client!(@old)
        Process.sleep(300)
        Probes.click_element("confirm_delete_yes")
        {:ok, context}
      end

      then_ "no second delete is logged, and the status line says it was deleted", context do
        assert gone_said?(@old),
               "no status line said the TODO had gone (status: " <>
                 "#{inspect(ViewStore.sync().status_message)})"

        Process.sleep(500)
        stored = MemexSeeder.stored_as_another_client!(context.uuid)

        refute "Deleted" in logs(stored),
               "the answer logged a delete on a TODO already gone: #{inspect(logs(stored))}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
