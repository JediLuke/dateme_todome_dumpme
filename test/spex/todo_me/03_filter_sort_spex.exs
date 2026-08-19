defmodule TodoMe.FilterSortSpex do
  @moduledoc "The filter and sort dropdowns change what the list shows."
  use SexySpex

  alias ScenicMcp.{Probes, Query}
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Filtering and sorting", description: "the toolbar drives the query", tags: [:filter] do
    scenario "choosing Needs triage" do
      when_ "the filter dropdown is opened and Needs triage chosen", context do
        # Needs triage is the 9th entry in the filter menu.
        AppReset.choose_option!(:filter_select, 8)
        {:ok, context}
      end

      then_ "only the untriaged TODO is visible, in the store and on screen" do
        assert AppReset.wait_for_todos(fn todos -> todos.filter == :needs_triage end)
        todos = AppReset.todos()

        assert Enum.map(todos.visible, & &1.title) == ["Old idea"]
        assert Query.text_visible?("Old idea")
        refute Query.text_visible?("Water the plants")
        :ok
      end
    end

    scenario "choosing Done" do
      when_ "the filter is set to Done", context do
        AppReset.reset_view!()
        AppReset.choose_option!(:filter_select, 12)
        {:ok, context}
      end

      then_ "only the completed TODO shows" do
        assert AppReset.wait_for_todos(fn todos -> todos.filter == :done end)
        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Shipped it"]
        :ok
      end
    end

    scenario "sorting by priority" do
      when_ "the filter is cleared and the sort set to priority", context do
        AppReset.reset_view!()
        TodoStore.set_filter(:all)
        AppReset.choose_option!(:sort_select, 1)
        {:ok, context}
      end

      then_ "the list is ordered by priority, on screen and not just in the store" do
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :priority_high end)
        visible = AppReset.todos().visible

        # The fixture's priorities are distinct, so there is exactly one right
        # order — the previous `hd(titles) in [...]` accepted either and so
        # could not fail on a broken sort.
        priorities = Enum.map(visible, &TodoMe.TestHelpers.AppReset.priority_of/1)
        assert priorities == Enum.sort(priorities, :desc)

        assert hd(visible).title == "Plan the cobalt expedition"

        # And the pane draws that order, which is the part the store cannot
        # vouch for.
        drawn = AppReset.rendered_titles()
        expected = visible |> Enum.map(& &1.title) |> Enum.take(length(drawn))
        assert drawn == expected
        :ok
      end
    end
  end

  # A dropdown's options are only clickable while it is open, and their ids
  # are internal to the widget, so they are chosen by their visible label.
end
