defmodule TodoMe.FilterSortSpex do
  @moduledoc "The filter and sort dropdowns change what the list shows."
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

  spex "Filtering and sorting", description: "the toolbar drives the query", tags: [:filter] do
    scenario "choosing Needs triage" do
      when_ "the filter dropdown is opened and Needs triage chosen", context do
        # Needs triage is the 9th entry in the filter menu.
        AppReset.choose_option!(:filter_select, 8)
        {:ok, context}
      end

      then_ "only the untriaged TODO is visible, in the store and on screen" do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "is:untriaged" end)
        todos = AppReset.todos()

        assert Enum.map(todos.visible, & &1.title) == ["Old idea"]
        assert AppReset.wait_for_text?("Old idea")
        assert AppReset.wait_for_no_text?("Water the plants")
        :ok
      end

      # QA B-103: a preset writes its query into the bar and resets the
      # store's filter to :all, so the box read "All" over an untriaged-only
      # list. With the list closed, only the box can draw the preset's name.
      then_ "the Filter box names the preset the bar now holds" do
        assert AppReset.wait_for_text?("Needs triage"),
               "the Filter box does not say Needs triage after choosing it"

        :ok
      end
    end

    # QA Q-019 / B-104: the user ruled that "High priority" means open work;
    # it wrote `priority:<=8`, which listed the done and cancelled TODOs too.
    scenario "choosing High priority" do
      when_ "the filter is set to High priority", context do
        AppReset.reset_view!()
        # High priority is the 4th entry in the filter menu.
        AppReset.choose_option!(:filter_select, 3)
        {:ok, context}
      end

      then_ "only open work at P1-P8 shows, and the box says so" do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "is:open priority:<=8" end),
               "the preset wrote #{inspect(AppReset.todos().search)}"

        titles = Enum.map(AppReset.todos().visible, & &1.title)
        refute "Shipped it" in titles
        refute "Cancelled thing" in titles
        assert "Read Widgex guide" in titles
        assert AppReset.wait_for_text?("High priority")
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
        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:done" end)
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

      then_ "the most urgent TODOs are at the top, on screen and not just in the store" do
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :priority_high end)
        visible = AppReset.todos().visible

        # "High first" means MOST URGENT first, and a lower number is more
        # urgent — P1 is labelled "now" in the ladder. So the expected order
        # is the P1s, then P2s, on down, with the unprioritised after all of
        # them. This assertion has been inverted before: an earlier version
        # asserted `:desc` here, agreeing with the code and the unit test and
        # disagreeing with what the words on the button mean. Manual QA
        # (2026-08-30) is the authority: "a top down list showing all the
        # P1's, then P whatevers, down to finally the unprioritized ones".
        # `AppReset.priority_of/1` reports unassigned as 0, so the expected
        # shape is ascending positives followed by a run of zeros — never a
        # zero in front of an assigned priority.
        #
        # Under All, done and cancelled TODOs come after every open one, in
        # the same order among themselves (QA Q-042): a sort asked "what
        # next?" has no slot for a finished task above an open P2.
        {open, finished} = Enum.split_while(visible, &(&1.status not in ["done", "cancelled"]))

        assert Enum.map(finished, & &1.title) == ["Shipped it", "Cancelled thing"],
               "expected the done P1 then the cancelled P5 after every open TODO, " <>
                 "got #{inspect(Enum.map(visible, & &1.title))}"

        priorities = Enum.map(open, &TodoMe.TestHelpers.AppReset.priority_of/1)
        {assigned, unassigned} = Enum.split_while(priorities, &(&1 != 0))

        assert assigned == Enum.sort(assigned),
               "expected ascending priorities (P1 first), got #{inspect(priorities)}"

        assert Enum.all?(unassigned, &(&1 == 0)),
               "unprioritised TODOs must all come after the prioritised ones"

        assert TodoMe.TestHelpers.AppReset.priority_of(hd(visible)) == 1

        # And the pane draws that order, which is the part the store cannot
        # vouch for.
        drawn = AppReset.rendered_titles()
        expected = visible |> Enum.map(& &1.title) |> Enum.take(length(drawn))
        assert drawn == expected
        :ok
      end

      # QA B-101: the closed box drew all of "Priority (high first)", and its
      # last letters ran under the ▾. With the list closed, only the box can
      # be drawing that label.
      then_ "the box shortens a label too long for it instead of drawing it under the caret" do
        assert AppReset.wait_for_text?("Priority (high")

        assert AppReset.wait_for_no_text?("Priority (high first)"),
               "the closed Sort box still draws the whole label over its caret"

        :ok
      end
    end

    scenario "changing the sort resets the scroll" do
      when_ "a long list is scrolled down and then re-sorted", context do
        AppReset.reset_view!()
        TodoMe.TestHelpers.MemexSeeder.seed_bulk!(40)
        TodoStore.set_filter(:all)
        TodoStore.set_sort(:title_asc)
        AppReset.todos()

        AppReset.scroll_list(-8)
        Process.sleep(400)
        scrolled_to = AppReset.rendered_titles()

        AppReset.choose_option!(:sort_select, 1)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :priority_high end)
        {:ok, Map.put(context, :scrolled_to, scrolled_to)}
      end

      then_ "the top of the new order is what is on screen", context do
        # A sort the user cannot see the top of is not a sort. The old offset
        # is usually still *valid* after re-sorting — the list is the same
        # length — so clamping never catches this; only an explicit reset can.
        first_visible = hd(AppReset.todos().visible).title

        assert AppReset.wait_for_text?(first_visible),
               "after re-sorting, the list is still parked at the old scroll position " <>
                 "(was showing #{inspect(Enum.take(context.scrolled_to, 3))})"

        drawn = AppReset.rendered_titles()
        assert hd(drawn) == first_visible
        {:ok, context}
      end
    end

    # QA B-103: a search runs over everything, setting the filter aside until
    # it is cleared, but the box went on naming the filter over a list it no
    # longer described ("Top priority" above a done TODO).
    scenario "a search sets the Filter box's filter aside" do
      given_ "the Top priority filter, which hides done TODOs", context do
        AppReset.reset_view!()
        TodoStore.set_filter({:top_priority, 25})
        assert AppReset.wait_for_todos(fn todos -> todos.filter == {:top_priority, 25} end)
        assert AppReset.wait_for_text?("Top priority")
        {:ok, context}
      end

      when_ "a done TODO is searched for", context do
        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("shipped")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "shipped" end)
        {:ok, context}
      end

      then_ "the search finds it, and the box no longer claims Top priority" do
        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Shipped it"]

        assert AppReset.wait_for_no_text?("Top priority"),
               "the Filter box still says Top priority while the search runs over everything"

        assert AppReset.wait_for_text?("All")
        :ok
      end

      when_ "the search is cleared", context do
        Probes.click_element("clear_search")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        {:ok, context}
      end

      then_ "the filter is back in charge, and the box names it again" do
        refute "Shipped it" in Enum.map(AppReset.todos().visible, & &1.title)
        assert AppReset.wait_for_text?("Top priority")
        :ok
      end
    end
  end

  # A dropdown's options are only clickable while it is open, and their ids
  # are internal to the widget, so they are chosen by their visible label.
end
