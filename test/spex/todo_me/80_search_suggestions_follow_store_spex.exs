defmodule TodoMe.SearchSuggestionsFollowStoreSpex do
  @moduledoc """
  QA B-131 (shift 20261014-094001): the search bar's suggestion popup was
  redrawn only on a keystroke, so a tag another client removed from its last
  TODO stayed on offer ("tag:zinc") until the user typed again.

  The query is typed with real keys; the other client writes through
  Memelex while the popup is open.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Search suggestions follow the store while the popup is open",
    description: "a tag no TODO has any more leaves the popup without a keystroke",
    tags: [:search, :suggestions, :memex] do
    scenario "another client removes the last use of a suggested tag" do
      given_ "\"Old idea\" tagged zinc, and `tag:` typed into the search bar", context do
        AppReset.reset_view!()
        MemexSeeder.write_as_another_client!("Old idea", "no priority, needs triage", ["zinc"])
        Keyboard.type("/")

        assert AppReset.wait_for_view(fn view -> view.focus == :search end),
               "/ did not focus search"

        Process.sleep(300)
        Keyboard.type("tag:")
        assert AppReset.wait_for_text?("tag:zinc"), "the popup did not offer tag:zinc"
        {:ok, context}
      end

      when_ "another client removes the tag", context do
        MemexSeeder.write_as_another_client!("Old idea", "no priority, needs triage", [])
        {:ok, context}
      end

      then_ "the popup stops offering it, with no keystroke", context do
        assert AppReset.wait_for_no_text?("tag:zinc"),
               "the search popup still offers tag:zinc, which no TODO has"

        assert AppReset.view().focus == :search, "the search bar lost the keyboard"
        AppReset.reset_view!()
        MemexSeeder.reset!()
        {:ok, context}
      end
    end
  end
end
