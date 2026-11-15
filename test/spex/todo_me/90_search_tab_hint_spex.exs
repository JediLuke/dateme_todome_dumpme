defmodule TodoMe.SearchTabHintSpex do
  @moduledoc """
  QA B-162 (shift 20261014-172001): the status bar offered "tab complete"
  whenever the search bar had the keyboard, even with no popup open, when
  Tab does nothing. The offer now belongs to the popup, which is there
  exactly when Tab has something to complete.

  Keys are real keystrokes (press, codepoint, release).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The search bar offers Tab only when Tab would complete something",
    description: "no popup, no \"tab complete\"; a popup says it and Tab does it",
    tags: [:search, :suggestions, :hints] do
    scenario "a search with nothing to complete" do
      given_ "the search bar holds `wat`, which matches a title and no facet", context do
        AppReset.reset_view!()
        Keyboard.type("/")

        assert AppReset.wait_for_view(fn view -> view.focus == :search end),
               "/ did not focus search"

        Process.sleep(300)
        Keyboard.type("wat")
        assert AppReset.wait_for_todos(&(&1.search == "wat")), "the search never became wat"
        {:ok, context}
      end

      then_ "nothing offers Tab, and Tab changes nothing", context do
        assert AppReset.wait_for_no_text?("tab complete"),
               "\"tab complete\" is offered with no completion on screen"

        Keyboard.chord(:key_tab)
        Process.sleep(400)
        assert AppReset.todos().search == "wat"
        assert AppReset.view().focus == :search, "Tab took the keyboard from search"
        {:ok, context}
      end
    end

    scenario "a search the popup can complete" do
      given_ "the search bar holds `s`, and the popup offers status:", context do
        AppReset.reset_view!()
        Keyboard.type("/")

        assert AppReset.wait_for_view(fn view -> view.focus == :search end),
               "/ did not focus search"

        Process.sleep(300)
        Keyboard.type("s")
        assert AppReset.wait_for_text?("status:"), "the popup did not offer status:"
        {:ok, context}
      end

      when_ "the user reads the offer and presses Tab", context do
        assert AppReset.wait_for_text?("tab complete"),
               "the popup is open but nothing says Tab completes it"

        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes the facet", context do
        assert AppReset.wait_for_todos(&(&1.search == "status:")),
               "Tab did not complete `s` to `status:`"

        assert AppReset.view().focus == :search
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
