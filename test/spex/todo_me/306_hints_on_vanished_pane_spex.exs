defmodule TodoMe.HintsOnVanishedPaneSpex do
  @moduledoc """
  The status bar's hints over a pane whose TODO another client deleted
  offer only the keys that still act there.

  From QA B-423 (shift 20261018-194001): after B-422 made Enter and space do
  nothing over "This TODO is no longer here", the bar still offered
  "enter open" and "space done".

  Since T-98 the status bar draws no key hints at all (help says the keys),
  so this now holds that the vanished pane brings none back.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @gone "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Hints over a pane whose TODO another client deleted",
    description: "offer no enter open or space done, which act on nothing there",
    tags: [:status_bar, :memex, :hints] do
    scenario "the open TODO is deleted elsewhere" do
      given_ "\"#{@gone}\" open, and no key hints", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"
        {:ok, context}
      end

      when_ "another client deletes it", context do
        # Setup, not a gesture: another client's write.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)
        assert AppReset.wait_for_text?("This TODO is no longer here")
        {:ok, context}
      end

      then_ "the pane stays open, and the bar offers no keys", context do
        assert is_binary(AppReset.view().selected_uuid), "the pane shut"
        Process.sleep(300)
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
