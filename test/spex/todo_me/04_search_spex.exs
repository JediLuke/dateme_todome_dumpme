defmodule TodoMe.SearchSpex do
  @moduledoc "Search finds a TODO by its body text, anywhere in the collection."
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Search", description: "typing filters across the whole collection", tags: [:search] do
    scenario "searching for a word that only appears in a description" do
      given_ "a filter that excludes the target", context do
        # The point of searching `all` rather than the filtered subset: with a
        # top-1 filter the target is not in `visible` at all.
        TodoStore.set_filter({:top_priority, 1})
        AppReset.todos()
        {:ok, context}
      end

      when_ "the search field is focused and a phrase typed", context do
        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("cobalt")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the matching TODO is found even though the filter excluded it" do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end)
        titles = AppReset.todos().visible |> Enum.map(& &1.title)

        assert titles == ["Plan the cobalt expedition"]
        assert AppReset.wait_for_text?("Plan the cobalt expedition")
        :ok
      end

      then_ "the status bar says it is showing matches, not a count of everything" do
        assert AppReset.wait_for_text?("matching")
        :ok
      end
    end

    scenario "clearing the search" do
      when_ "the clear button is clicked", context do
        Probes.click_element("clear_search")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the search is empty in the store and the filter is back in charge" do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        assert length(AppReset.todos().visible) == 1
        :ok
      end
    end

    scenario "a search with no matches explains itself" do
      when_ "a phrase that matches nothing is typed", context do
        AppReset.reset_view!()
        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("zzzznothing")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the empty state names the search rather than blaming the filter" do
        assert AppReset.wait_for_todos(fn todos -> todos.visible == [] end)
        assert AppReset.wait_for_text?("No TODOs match")
        :ok
      end
    end
  end
end
