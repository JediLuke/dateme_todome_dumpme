defmodule TodoMe.CaptureSpex do
  @moduledoc """
  S2 — Capture a thought without losing your place.

  *"I'm halfway down a filtered list and I've just remembered something."*

  The interruption has to be cheap. Capturing a TODO must not cost you the
  filter you set, the sort you chose, or the place you had scrolled to — and
  the thing you just captured has to appear where the sort says it belongs.

  The second scenario is the direct regression test for the defect found by
  hand on 2026-08-24: the tools bar's New TODO button worked once and then
  ignored every later click, with nothing in the log. `05_create_todo_spex`
  opens the dialog with `n` and opens it once, so it could not see this. Here
  the button itself is clicked, three times, with the dialog dismissed between.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  # Longer than any viewport, so there is a scroll position to lose.
  @bulk 40
  @captured "Ring the dentist back"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "Capturing a thought mid-task",
    description: "the interruption costs nothing",
    tags: [:journey, :capture] do
    scenario "the New TODO button keeps working" do
      when_ "the button is clicked, dismissed, and clicked again", context do
        AppReset.reset_view!()

        # A dropdown left open by an earlier spex covers the screen with its
        # dismiss scrim, and the first click anywhere is spent closing it —
        # correct for a menu, fatal for a scenario that counts clicks. Spend
        # that click here so the three below are all real ones.
        Probes.click(5, 5)
        Process.sleep(400)

        opened =
          Enum.map(1..3, fn attempt ->
            Probes.click_element("new_todo")
            Process.sleep(900)

            opened? = AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

            Probes.send_keys("escape", [])
            Process.sleep(500)
            assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)

            {attempt, opened?}
          end)

        {:ok, Map.put(context, :opened, opened)}
      end

      then_ "it opened the dialog every single time", context do
        for {attempt, opened?} <- context.opened do
          assert opened?,
                 "the New TODO button did not open the dialog on click #{attempt} of 3 — " <>
                   "it worked earlier in this very scenario"
        end

        {:ok, context}
      end
    end

    scenario "capturing keeps the filter, the sort and the place" do
      when_ "a filter and a sort are chosen and the list scrolled down", context do
        AppReset.reset_view!()

        # All, so the bulk rows are in play; Title A-Z, so the sort position
        # of anything new is predictable rather than incidental.
        AppReset.choose_option!(:filter_select, 1)
        AppReset.choose_option!(:sort_select, 6)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :all and todos.sort == :title_asc
               end),
               "the filter and sort dropdowns did not both reach the store"

        AppReset.scroll_list(-6)
        Process.sleep(500)

        on_screen = AppReset.rendered_titles()

        refute on_screen == [],
               "nothing is rendered after scrolling, so there is no place to lose"

        {:ok, Map.put(context, :on_screen, on_screen)}
      end

      when_ "a TODO is captured without touching anything else", context do
        Probes.click_element("new_todo")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        Keyboard.type(@captured)
        Process.sleep(600)
        Probes.click_element("create_todo")
        Process.sleep(900)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.count(todos.all, &(&1.title == @captured)) == 1
               end),
               "the captured TODO was not saved exactly once"

        {:ok, context}
      end

      then_ "the dialog has gone and the filter and sort are untouched", context do
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)

        todos = AppReset.todos()

        assert todos.filter == :all,
               "capturing a TODO reset the filter to #{inspect(todos.filter)}"

        assert todos.sort == :title_asc,
               "capturing a TODO reset the sort to #{inspect(todos.sort)}"

        {:ok, context}
      end

      then_ "the new TODO sits where the sort says, not at either end", context do
        visible = Enum.map(AppReset.todos().visible, & &1.title)
        index = Enum.find_index(visible, &(&1 == @captured))

        assert index, "the captured TODO is not in the visible list at all"

        # Title A-Z over "Bulk row NNN" and the named fixture: "Ring the
        # dentist back" belongs in the middle, so landing first or last would
        # mean the sort was not applied to it.
        assert visible == Enum.sort_by(visible, &String.downcase/1),
               "the visible list is no longer in title order after a capture"

        {:ok, context}
      end

      then_ "the list did not jump back to the top", context do
        # Product-level: the same rows a person was looking at are still the
        # rows on screen. A capture that silently scrolled home would lose
        # every one of them.
        still_on_screen = MapSet.new(AppReset.rendered_titles())
        was_on_screen = MapSet.new(context.on_screen)

        kept = MapSet.intersection(still_on_screen, was_on_screen)

        assert MapSet.size(kept) > 0,
               "not one of the rows on screen before the capture is still there — " <>
                 "the list jumped. Was #{inspect(Enum.take(context.on_screen, 5))}, " <>
                 "now #{inspect(Enum.take(Enum.to_list(still_on_screen), 5))}"

        {:ok, context}
      end
    end
  end
end
