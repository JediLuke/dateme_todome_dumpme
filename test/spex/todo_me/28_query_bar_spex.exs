defmodule TodoMe.QueryBarSpex do
  @moduledoc """
  The query bar — the Datadog-shaped search decided in
  `SEARCH_AND_SUBTASKS_PROPOSAL.md`.

  Two product claims, hand-QA'd 2026-08-30 before being written down:

  1. Typing `facet:value` tokens filters the list — the language, not the
     old substring search, drives what is visible.
  2. Choosing a preset from the dropdown *writes its query into the bar*
     (filter resets to `:all`), so the bar is the single source of filtering
     truth and nothing combines invisibly — the answer to "what do the
     dropdown and the search box do when both are set?".
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The query bar",
    description: "facet tokens filter; presets fill the bar",
    tags: [:journey, :query] do
    scenario "typing a facet query" do
      when_ "status:blocked is typed into the bar", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("status:blocked")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "only the blocked TODO is visible", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.map(todos.visible, & &1.title) == ["Read Widgex guide"]
               end),
               "status:blocked did not narrow to the blocked TODO: " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title))

        {:ok, context}
      end

      when_ "a tag token is added to a tag-bearing collection", context do
        # The seeds carry date tags; combine facets with free text instead:
        # tokens AND together.
        Keyboard.type(" widgex")
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the AND of both still matches, and a miss matches nothing", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.map(todos.visible, & &1.title) == ["Read Widgex guide"]
               end)

        Keyboard.type(" zzz")
        Process.sleep(500)

        assert AppReset.wait_for_todos(fn todos -> todos.visible == [] end),
               "an impossible query still matched something"

        {:ok, context}
      end
    end

    scenario "due:<7d, the bar's own hint, keeps the overdue TODO (B-062)" do
      when_ "due:<7d is typed into the bar with real keys", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("due:<7d")
        {:ok, context}
      end

      then_ "the overdue tap is listed beside the bill due in five days", context do
        # Fixture: the tap was due three days ago, the bill is due in five;
        # nothing else has a due date. "Due in under a week" must not drop
        # the one that is already late.
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "due:<7d" and
                   Enum.sort(Enum.map(todos.visible, & &1.title)) ==
                     ["Fix the leaking tap", "Pay the electricity bill"]
               end),
               "due:<7d did not list the overdue TODO with the one due soon " <>
                 "(search = #{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title)) <> ")"

        {:ok, context}
      end

      then_ "a whole token leaves nothing to suggest, so the first row is uncovered (B-079)",
            context do
        # The popup used to echo `due:<7d` back as its one row, drawn over the
        # first card. A press where that row sat (the point the scenario
        # below uses for the first popup row) must now reach the card.
        tap = AppReset.todo!("Fix the leaking tap")
        Probes.click(60, 44 + 15)

        assert AppReset.wait_for_view(&(&1.selected_uuid == tap.uuid)),
               "a press on the first row under a fully typed token did not open it " <>
                 "(selected = #{inspect(AppReset.view().selected_uuid)}, search = " <>
                 "#{inspect(AppReset.todos().search)})"

        assert AppReset.todos().search == "due:<7d"
        {:ok, context}
      end
    end

    scenario "an exact date, as the card prints it, finds its TODO (B-137)" do
      when_ "due: and the bill's own due date are typed with real keys", context do
        # The fixture's bill is due five days from the store's today; its
        # card reads "due <that ISO date>".
        day = Date.add(AppReset.todos().today, 5) |> Date.to_iso8601()
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("due:" <> day)
        {:ok, Map.put(context, :day, day)}
      end

      then_ "only the bill is listed, and date: finds it the same way", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "due:" <> context.day and
                   Enum.map(todos.visible, & &1.title) == ["Pay the electricity bill"]
               end),
               "due:#{context.day} did not find the bill due that day " <>
                 "(search = #{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title)) <> ")"

        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("date:" <> context.day)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "date:" <> context.day and
                   Enum.map(todos.visible, & &1.title) == ["Pay the electricity bill"]
               end),
               "date:#{context.day} did not find the bill " <>
                 "(visible = #{inspect(Enum.map(AppReset.todos().visible, & &1.title))})"

        {:ok, context}
      end
    end

    scenario "a typed space ends a term without covering its results (B-136)" do
      when_ "a word and a space are typed with real keys", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("water ")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "water " and
                   Enum.map(todos.visible, & &1.title) == ["Water the plants"]
               end),
               "water did not narrow to its TODO " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        Process.sleep(400)
        {:ok, context}
      end

      then_ "a press where the facet list's first row would sit opens the result", context do
        # The space used to reopen all eight facets over the list, so this
        # press took `tag:` instead of the one TODO the word had found.
        plants = AppReset.todo!("Water the plants")
        Probes.click(60, 44 + 15)

        assert AppReset.wait_for_view(&(&1.selected_uuid == plants.uuid)),
               "a press on the only result after a typed space did not open it " <>
                 "(selected = #{inspect(AppReset.view().selected_uuid)}, search = " <>
                 "#{inspect(AppReset.todos().search)})"

        assert AppReset.todos().search == "water "
        {:ok, context}
      end

      then_ "a picked value still leads to the facets for the next token", context do
        # The mouse-only route (USER_STORIES "Query-bar discoverability"):
        # status: by keys, its third value by click, then `+ add a filter`
        # (QA Q-032; spex 149), then the next facet.
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("status:")
        assert AppReset.wait_for_todos(&(&1.search == "status:"))
        Process.sleep(400)
        Probes.click(60, 44 + 15 + 2 * 26)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked ")),
               "clicking status:blocked did not complete the token " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        Process.sleep(500)
        Probes.click(60, 44 + 15)
        # Past the pick's double-click hold on the same row (QA B-334).
        Process.sleep(700)
        Probes.click(60, 44 + 15)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked tag:")),
               "after a picked value the facet stage did not reopen " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end
    end

    scenario "the bar teaches its own language" do
      when_ "the empty bar is focused and a facet then a value are clicked", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(500)

        # First popup row is `tag:` — click it. The popup sits 2px under the
        # bar (bar at 10..42 since T-95 part 2), rows 26px.
        Probes.click(60, 44 + 15)
        Process.sleep(500)

        assert AppReset.wait_for_todos(fn todos -> todos.search == "tag:" end),
               "clicking the tag: facet did not write it into the bar " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end

      then_ "the list does not blank while the facet waits for its value (B-057)", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "tag:" and length(todos.visible) == length(todos.all)
               end),
               "the bare tag: facet filtered the list as free text " <>
                 "(visible = #{length(AppReset.todos().visible)} of #{length(AppReset.todos().all)})"

        # Typed with real keys too: `status:` is the moment before a value.
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        Keyboard.type("status:")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "status:" and length(todos.visible) == length(todos.all)
               end),
               "typing status: blanked the list " <>
                 "(search = #{inspect(AppReset.todos().search)}, " <>
                 "visible = #{length(AppReset.todos().visible)})"

        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        Probes.click(60, 44 + 15)
        Process.sleep(500)

        assert AppReset.wait_for_todos(fn todos -> todos.search == "tag:" end),
               "re-picking tag: failed (search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end

      then_ "the value stage completes the token and filters", context do
        # With `tag:` in the bar the popup now offers live tags; the fixture
        # has none, so type a letter of nothing — instead assert the two-stage
        # engine store-side and finish by typing a value.
        Keyboard.type("nothing")
        Process.sleep(400)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "tag:nothing" and todos.visible == []
               end),
               "the completed facet plus a typed value did not filter " <>
                 "(search = #{inspect(AppReset.todos().search)}, " <>
                 "visible = #{inspect(Enum.map(AppReset.todos().visible, & &1.title))})"

        {:ok, context}
      end
    end

    scenario "presets fill the bar" do
      when_ "the Overdue preset is chosen from the dropdown", context do
        AppReset.reset_view!()
        # Top priority, All, Active, High priority, Next 30 days, This week,
        # This month, Overdue
        AppReset.choose_option!(:filter_select, 7)
        {:ok, context}
      end

      then_ "the bar holds is:overdue, the filter is :all, and the rows match", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "is:overdue" and todos.filter == :all
               end),
               "the preset did not route through the bar: " <>
                 inspect(%{
                   search: AppReset.todos().search,
                   filter: AppReset.todos().filter
                 })

        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Fix the leaking tap"]

        # And the bar SHOWS the query — the teaching half of the decision.
        assert AppReset.wait_for_text?("is:overdue")
        {:ok, context}
      end

      then_ "editing the bar edits the filter — one mechanism", context do
        AppReset.focus_field!(:search_field)
        # The focus click lands at the field's left edge, so the cursor sits
        # at position 0 — jump to the end before editing.
        Probes.send_keys("end", [])
        Process.sleep(200)
        # is:overdue -> is:open by editing the text
        Enum.each(1..7, fn _n -> Probes.send_keys("backspace", []) end)
        Process.sleep(300)
        Keyboard.type("open")
        Process.sleep(500)

        assert AppReset.wait_for_todos(fn todos ->
                 titles = Enum.map(todos.visible, & &1.title)

                 "Shipped it" not in titles and "Cancelled thing" not in titles and
                   length(titles) > 2
               end),
               "editing the preset's query in place did not refilter"

        {:ok, context}
      end
    end

    scenario "editing inside the query keeps the caret where it is (B-059)" do
      when_ "a word is typed into the middle of a query with real keys", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("water plants")

        assert AppReset.wait_for_todos(fn todos -> todos.search == "water plants" end),
               "typing did not reach the store (search = #{inspect(AppReset.todos().search)})"

        # Caret back to just before "plants", then insert a word there.
        Enum.each(1..6, fn _n -> Keyboard.chord(:key_left) end)
        Keyboard.type("the ")
        {:ok, context}
      end

      then_ "the word lands at the caret, not split around the store's echo", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "water the plants" and
                   Enum.map(todos.visible, & &1.title) == ["Water the plants"]
               end),
               "the edit was scattered: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end
    end

    scenario "the popup works from the keyboard (B-060)" do
      when_ "a facet fragment is typed and Tab pressed", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("sta")
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes the only facet that fits", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:" end),
               "Tab did not complete `sta`: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      when_ "Down walks to the second value and Enter takes it", context do
        Process.sleep(300)
        Keyboard.chord(:key_down)
        Keyboard.chord(:key_down)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the highlighted value is completed and the bar keeps the keyboard", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "status:in_progress " and
                   Enum.map(todos.visible, & &1.title) == ["Water the plants"]
               end),
               "Down, Down, Enter did not pick in_progress: search = " <>
                 inspect(AppReset.todos().search)

        assert AppReset.wait_for_view(&(&1.focus == :search)),
               "Enter on a highlighted row left the bar (focus #{inspect(AppReset.view().focus)})"

        # With no highlight, Enter still means "done searching".
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_view(&(&1.focus == :list)),
               "Enter with no highlight did not return to the list"

        {:ok, context}
      end
    end

    scenario "This week lists a TODO planned this week but due later (Q-018)" do
      given_ "Old idea is planned for today and due ten days out", context do
        # Fixture setup through the store; the gesture under test is the
        # preset. A week ends at most six days after today, so day 10 is
        # always outside it.
        AppReset.reset_view!()
        todo = Enum.find(TodoStore.sync().all, &(&1.title == "Old idea"))
        TodoStore.set_due_date(todo.uuid, Date.add(TodoStore.today(), 10))
        TodoStore.set_planned_date(todo.uuid, TodoStore.today())
        TodoStore.sync()
        {:ok, context}
      end

      when_ "This week is chosen from the Filter dropdown", context do
        # Top priority, All, Active, High priority, Next 30 days, This week
        AppReset.choose_option!(:filter_select, 5)
        {:ok, context}
      end

      then_ "the bar holds date:this_week and Old idea is listed", context do
        listed? =
          AppReset.wait_for_todos(fn todos ->
            todos.search == "date:this_week" and
              Enum.any?(todos.visible, &(&1.title == "Old idea"))
          end)

        seen = AppReset.todos()
        MemexSeeder.reset!()

        assert listed?,
               "This week left out the TODO planned today (search = " <>
                 "#{inspect(seen.search)}, visible = " <>
                 "#{inspect(Enum.map(seen.visible, & &1.title))})"

        {:ok, context}
      end
    end
  end
end
