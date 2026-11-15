defmodule TodoMe.EscClearsSearchSpex do
  @moduledoc """
  QA B-058, Q-016's answer: "Esc from the bar returns to the list. On the
  list, with nothing open and a search active, Esc clears the search."

  The empty-search hint had long said "esc or the x button clears the
  search" while Esc never did.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp search_for!(text) do
    Keyboard.type("/")
    assert AppReset.wait_for_view(fn view -> view.focus == :search end), "/ did not focus search"
    Process.sleep(300)
    Keyboard.type(text)

    assert AppReset.wait_for_todos(fn todos -> todos.search == text end),
           "the bar never ran #{inspect(text)}: #{inspect(AppReset.todos().search)}"
  end

  spex "Esc clears the search",
    description: "the empty-search hint tells the truth",
    tags: [:search] do
    scenario "the first Esc leaves the bar, the second clears the search" do
      given_ "a search that matches nothing, typed into the bar", context do
        AppReset.reset_view!()
        search_for!("zzqx")
        assert AppReset.todos().visible == [], "zzqx should match nothing"
        {:ok, context}
      end

      when_ "Esc is pressed once", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "focus is back on the list and the search is kept", context do
        assert AppReset.wait_for_view(fn view -> view.focus == :list end),
               "the first Esc did not return to the list"

        assert AppReset.todos().search == "zzqx", "the first Esc already cleared the search"
        {:ok, context}
      end

      when_ "Esc is pressed again", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the search is cleared and the whole list is back", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "" and length(todos.visible) == length(MemexSeeder.titles())
               end),
               "the second Esc did not clear the search: #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end
    end

    scenario "with a TODO open, Esc closes it before touching the search" do
      given_ "a search, then a result opened with Enter", context do
        AppReset.reset_view!()
        search_for!("cobalt")
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.focus == :list end)
        Keyboard.type("j")
        assert AppReset.wait_for_todos(fn todos -> todos.cursor != nil end), "j set no cursor"
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end),
               "Enter did not open the result"

        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the details pane closes and the search stays", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end),
               "Esc did not close the details pane"

        assert AppReset.todos().search == "cobalt", "Esc cleared the search before the pane"
        {:ok, context}
      end

      when_ "Esc is pressed once more", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "now the search is cleared", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end),
               "the last Esc did not clear the search: #{inspect(AppReset.todos().search)}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
