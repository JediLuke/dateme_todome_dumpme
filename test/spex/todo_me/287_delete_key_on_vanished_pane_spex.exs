defmodule TodoMe.DeleteKeyOnVanishedPaneSpex do
  @moduledoc """
  `x` while the details pane says "This TODO is no longer here" asks
  nothing: there is nothing left to delete.

  From QA B-398 (shift 20261018-095001): `x` opened "Delete this TODO? /
  (no TODO selected)" with Delete focused, whose answer deleted nothing
  and said nothing.
  """
  use SexySpex

  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @gone "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The delete key on a pane whose TODO another client deleted",
    description: "asks nothing, as there is nothing to delete",
    tags: [:delete, :memex, :keyboard] do
    scenario "x after the open TODO was deleted elsewhere" do
      given_ "\"#{@gone}\" open, then deleted by another client", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)
        assert AppReset.wait_for_text?("This TODO is no longer here")
        {:ok, context}
      end

      when_ "x is pressed", context do
        Process.sleep(300)
        Keyboard.type("x")
        {:ok, context}
      end

      then_ "no delete confirm opens", context do
        refute AppReset.wait_for_view(&(&1.dialog == :confirm_delete), 1_000),
               "x asked to delete a TODO that is gone (dialog: " <>
                 "#{inspect(ViewStore.sync().dialog)})"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
