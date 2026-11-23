defmodule TodoMe.BoardSearchHintSpex do
  @moduledoc """
  Enter and Esc in the search bar go back to the view it was pressed on.

  From QA B-280 (shift 20261016-121001): with the search bar pressed on
  the board, the status bar said "enter/esc back to list", though Esc left
  the board on screen with the keyboard on its cards. The calendar said the
  same.

  The board is chosen from the View box and the bar pressed with the mouse;
  Esc is a real key press. Since T-98 the status bar draws no key hints, so
  where Esc goes is read from the store, on the board and on the calendar,
  and the bar is checked to name no keys.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "The search bar gives the keyboard back to the view it was pressed on",
    description: "on the board it says board, on the calendar calendar",
    tags: [:kanban, :query, :status_bar] do
    scenario "the bar pressed on the board, then on the calendar" do
      given_ "the board, chosen from the View box", context do
        AppReset.reset!()
        AppReset.press_element!(:view_seg_kanban)
        assert AppReset.wait_for_view(&(&1.mode == :kanban)), "the board never opened"
        {:ok, context}
      end

      when_ "the search bar is pressed", context do
        AppReset.focus_field!(:search_field)
        {:ok, context}
      end

      then_ "the bar has the keyboard on the board, and no key hint is drawn", context do
        assert AppReset.wait_for_view(&(&1.focus == :search and &1.mode == :kanban))
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"

        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the board is still on screen and has the keyboard", context do
        assert AppReset.wait_for_view(&(&1.focus == :list and &1.mode == :kanban)),
               "Esc left #{inspect(Map.take(AppReset.view(), [:mode, :focus]))}"

        {:ok, context}
      end

      when_ "the calendar is chosen and the bar pressed", context do
        AppReset.press_element!(:view_seg_calendar)
        assert AppReset.wait_for_view(&(&1.mode == :calendar)), "the calendar never opened"
        AppReset.focus_field!(:search_field)
        {:ok, context}
      end

      then_ "the bar has the keyboard on the calendar", context do
        assert AppReset.wait_for_view(&(&1.focus == :search and &1.mode == :calendar))
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"
        {:ok, context}
      end

      when_ "Esc is pressed on the calendar", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the calendar is still the view, and the bar has let go", context do
        assert AppReset.wait_for_view(&(&1.focus == :list and &1.mode == :calendar)),
               "Esc left #{inspect(Map.take(AppReset.view(), [:mode, :focus]))}"

        {:ok, context}
      end
    end
  end
end
