defmodule TodoMe.EmptyStoreSearchSaysNoTodosYetSpex do
  @moduledoc """
  With no TODOs at all, the list says "No TODOs yet" even while a search
  (or a Filter preset, which writes one) is running. It used to say
  `No TODOs match "random:20"` / "esc or the x button clears the search",
  as if the query were at fault, though clearing it shows nothing either.

  From QA B-440 (shift 20261019-025001). The store is emptied as another
  memex client would; the search is typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  spex "An empty store says No TODOs yet under a search",
    description: "nothing exists, so the empty list blames no query",
    tags: [:search, :list] do
    scenario "random:20 on a memex with no TODOs" do
      given_ "a memex with no TODOs", context do
        AppReset.reset_view!()
        MemexSeeder.delete_prefixed_as_another_client!("")
        assert AppReset.wait_for_todos(&(&1.all == []))
        assert AppReset.wait_for_text_matching?(~r/^No TODOs yet$/)
        {:ok, context}
      end

      then_ "the status bar's left end is nothing open alone, no count", context do
        assert AppReset.wait_for_text_matching?(~r/^nothing open$/),
               "an empty store's status bar does not say nothing open"

        refute AppReset.wait_for_text_matching?(~r/^(no TODOs yet|0 of 0 TODOs)$/, 600),
               "the status bar repeats the list's No TODOs yet"

        {:ok, context}
      end

      when_ "random:20 is typed into the search bar", context do
        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("random:20")
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_todos(&(&1.search == "random:20"))
        {:ok, context}
      end

      then_ "the list still says there are no TODOs yet", context do
        Process.sleep(300)

        assert AppReset.wait_for_text_matching?(~r/^No TODOs yet$/),
               "an empty store under a search did not say No TODOs yet"

        # The fixed frame looks like the given one, so a single look could
        # pass before the list redraws: watch for the bad line (QA B-447).
        refute AppReset.wait_for_text?(~s(No TODOs match "random:20"), 1_200),
               "an empty store blamed the search"

        {:ok, context}
      end

      then_ "the status bar says 0 matching, then nothing open (T-98, shell spec §3)", context do
        assert AppReset.wait_for_text_matching?(~r/^0 matching "random:20"$/)

        assert AppReset.wait_for_text_matching?(~r/^nothing open$/),
               "an empty store's status bar does not say nothing open"

        {:ok, context}
      end
    end
  end
end
