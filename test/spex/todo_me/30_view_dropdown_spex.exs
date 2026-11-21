defmodule TodoMe.ViewDropdownSpex do
  @moduledoc """
  The view switch in the tools bar moves between list, kanban and calendar.

  It replaced a View dropdown (T-95 part 1b-1, shell spec §2 item 1), which
  replaced a List/Kanban toggle button that could only ever reach two of the
  three views. Each segment is pressed by its registered bounds and asserted
  against the view store. (The file keeps its old name so its history
  follows it; spex 343 covers the switch's own rules.)
  """
  use SexySpex

  alias Calendex.Core.Grid
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # The calendar draws the app's month (its today, in its zone) as its title.
  defp month_title do
    today = AppReset.todos().today
    Grid.title(Grid.for_month(today, today))
  end

  spex "View switch",
    description: "one press reaches every view",
    tags: [:journey, :dropdown, :kanban, :calendar] do
    scenario "pressing Board" do
      when_ "Board is pressed", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        AppReset.press_element!(:view_seg_kanban)
        {:ok, context}
      end

      then_ "the view store is in kanban mode and the board is up" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_text?("Untriaged")
        assert AppReset.wait_for_text_matching?(~r/^Untriaged  \d+$/), "no board column header"
        :ok
      end
    end

    scenario "pressing Calendar" do
      when_ "Calendar is pressed", context do
        AppReset.press_element!(:view_seg_calendar)
        {:ok, context}
      end

      then_ "the view store is in calendar mode and the month is drawn" do
        assert AppReset.wait_for_view(fn view -> view.mode == :calendar end)
        # Drawn, not only chosen: the next press closes the calendar, and a
        # pane closed while it is still starting logs Scenic's error (U-137).
        assert AppReset.wait_for_text?(month_title()), "the calendar's month never drew"
        :ok
      end
    end

    scenario "pressing List" do
      when_ "List is pressed", context do
        AppReset.press_element!(:view_seg_list)
        {:ok, context}
      end

      then_ "the list is showing again" do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end

    scenario "a segment pressed with the Filter list open" do
      when_ "the Filter list is open and Board is pressed", context do
        {_x, _y} = AppReset.click_element_at!(:filter_select)
        assert AppReset.wait_for_text?("Needs triage"), "the Filter list did not open"
        AppReset.press_element!(:view_seg_kanban)
        {:ok, context}
      end

      then_ "the board is up and the option list has gone" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end),
               "the press only closed the list"

        assert AppReset.wait_for_no_text?("Needs triage")
        TodoMe.RadixCache.ViewStore.show_list()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end
  end
end
