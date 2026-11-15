defmodule TodoMe.HintsOnVanishedPaneSpex do
  @moduledoc """
  The status bar's hints over a pane whose TODO another client deleted
  offer only the keys that still act there.

  From QA B-423 (shift 20261018-194001): after B-422 made Enter and space do
  nothing over "This TODO is no longer here", the bar still offered
  "enter open" and "space done".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @gone "Old idea"
  @plain ~r/^j\/k move\s+enter open\s+space done\s+n new\s+\/ search$/
  @vanished ~r/^j\/k move\s+n new\s+\/ search$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Hints over a pane whose TODO another client deleted",
    description: "drop enter open and space done, which act on nothing there",
    tags: [:status_bar, :memex, :hints] do
    scenario "the open TODO is deleted elsewhere" do
      given_ "\"#{@gone}\" open, with the list's usual hints", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_text_matching?(@plain), "the usual hints are not drawn"
        {:ok, context}
      end

      when_ "another client deletes it", context do
        # Setup, not a gesture: another client's write.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)
        assert AppReset.wait_for_text?("This TODO is no longer here")
        {:ok, context}
      end

      then_ "the hints offer only j/k, n and /", context do
        assert AppReset.wait_for_text_matching?(@vanished),
               "hints drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/j\/k/)))

        refute AppReset.wait_for_text_matching?(@plain, 300)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
