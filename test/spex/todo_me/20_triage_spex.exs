defmodule TodoMe.TriageSpex do
  @moduledoc """
  S1 — Monday morning triage.

  *"I have a pile of untriaged TODOs and I want to sort them out."*

  Filter to the untriaged pile, then work down it giving each one a priority,
  and watch it leave the filter as it is triaged.

  This is a journey, not a feature check. The twelve feature spex each do one
  thing once and pass while the app misbehaves; the two defects found by hand
  on 2026-08-24 were both *state left behind by the previous interaction* —
  the New TODO button ignoring its second click, and a component dying during
  init only once something else had already run. So the assertion that matters
  most here is not that triaging works, it is that triaging works the fifth
  time as well as the first.

  Everything asserted is something a person could see: what is on screen, and
  what any other memex client would read back out of the store. No PIDs, no
  layer sets, no renderizer branches — `test/gui/renderizer_test.exs` owns
  those, and a product test that knew them would break every time the
  implementation improved.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  # Enough to outlast any first-time luck, few enough to keep the run short.
  @triage_count 5
  @pile_size 8

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_untriaged!(@pile_size)
    :ok
  end

  spex "Monday morning triage",
    description: "work down the untriaged pile, one TODO at a time",
    tags: [:journey, :triage] do
    scenario "the untriaged pile is there to be worked" do
      when_ "the filter is set to Needs triage", context do
        # Top priority, All, Active, High priority, Next 30 days, This week,
        # This month, Overdue, Needs triage
        AppReset.choose_option!(:filter_select, 8)
        {:ok, context}
      end

      then_ "every untriaged row is in it, and nothing already prioritised is", context do
        # Since the query bar landed (2026-08-30), a preset writes its query
        # into the bar rather than setting the legacy filter — the bar is the
        # single source of filtering truth.
        assert AppReset.wait_for_todos(fn todos -> todos.search == "is:untriaged" end),
               "the preset did not write its query into the bar"

        todos = AppReset.todos()
        visible = MapSet.new(todos.visible, & &1.title)

        for n <- 1..@pile_size do
          title = MemexSeeder.untriaged_title(n)

          assert MapSet.member?(visible, title),
                 "#{title} has no priority but the untriaged filter does not show it"
        end

        # "Shipped it" is done and "Cancelled thing" is cancelled: both are
        # terminal, so neither is waiting to be triaged no matter what
        # priority they carry.
        refute MapSet.member?(visible, "Shipped it")
        refute MapSet.member?(visible, "Cancelled thing")

        {:ok, Map.put(context, :pile_before, MapSet.size(visible))}
      end

      then_ "the pile is on screen, not merely in the store" do
        assert AppReset.wait_for_text?(MemexSeeder.untriaged_title(1))
        :ok
      end
    end

    scenario "working down the pile empties it, one at a time" do
      when_ "each of the first few is opened and given a priority", context do
        pile_before = AppReset.todos().visible |> length()

        triaged =
          Enum.map(1..@triage_count, fn n ->
            title = MemexSeeder.untriaged_title(n)

            AppReset.click_todo!(title)
            Process.sleep(700)

            # The details pane must be showing this TODO before its dropdown
            # is touched. On the fifth pass as much as the first — a pane that
            # had died on the way here would leave the click landing on
            # nothing and the assertion below would be the only warning.
            assert AppReset.wait_for_text?(title),
                   "the details pane is not showing #{title} — it did not survive to pass #{n}"

            # No priority, P1, P2, P3, P5, P8, P13, P21, P34, P55, P89
            AppReset.choose_option!(:priority_select, 1)

            assert AppReset.wait_for_todos(fn todos ->
                     todo = Enum.find(todos.all, &(&1.title == title))
                     todo && AppReset.priority_of(todo) == 1
                   end),
                   "P1 did not save on pass #{n} of #{@triage_count}"

            title
          end)

        {:ok, context |> Map.put(:triaged, triaged) |> Map.put(:pile_before, pile_before)}
      end

      then_ "each one left the pile as it was triaged", context do
        visible = MapSet.new(AppReset.todos().visible, & &1.title)

        for title <- context.triaged do
          refute MapSet.member?(visible, title),
                 "#{title} now has a priority but is still in the untriaged filter"
        end

        {:ok, context}
      end

      then_ "the pile shrank by exactly the number triaged, and no more", context do
        # A filter that recomputes wrongly under mutation tends to drop the
        # whole tail rather than one row, so the count is the assertion.
        assert length(AppReset.todos().visible) == context.pile_before - @triage_count
        {:ok, context}
      end

      then_ "the rows still waiting are still there and still workable", context do
        remaining =
          for n <- (@triage_count + 1)..@pile_size, do: MemexSeeder.untriaged_title(n)

        visible = MapSet.new(AppReset.todos().visible, & &1.title)

        for title <- remaining do
          assert MapSet.member?(visible, title),
                 "#{title} was never triaged but has vanished from the pile"
        end

        # The cursor must have landed on something real rather than falling
        # off the end as the rows underneath it disappeared.
        view = AppReset.view()

        if view.selected_uuid do
          assert Enum.any?(AppReset.todos().all, &(&1.uuid == view.selected_uuid)),
                 "the details pane is open on a TODO that no longer exists"
        end

        {:ok, context}
      end
    end
  end
end
