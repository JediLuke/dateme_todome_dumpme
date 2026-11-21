defmodule TodoMe.BoardSearchHintSpex do
  @moduledoc """
  The search bar's hint names the view Enter and Esc go back to.

  From QA B-280 (shift 20261016-121001): with the search bar pressed on
  the board, the status bar said "enter/esc back to list", though Esc left
  the board on screen with the keyboard on its cards. The calendar said the
  same.

  The board is chosen from the View box and the bar pressed with the mouse;
  Esc is a real key press. The hint is read off the screen, the view from
  the store.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "The search bar's hint names the view it goes back to",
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

      then_ "the hint says Enter and Esc go back to the board", context do
        assert AppReset.wait_for_view(&(&1.focus == :search))

        assert AppReset.wait_for_text?("enter/esc back to board"),
               "the hint never named the board"

        refute AppReset.wait_for_text?("enter/esc back to list", 300),
               "the hint still says the list"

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

      then_ "the hint names the calendar", context do
        assert AppReset.wait_for_view(&(&1.focus == :search))

        assert AppReset.wait_for_text?("enter/esc back to calendar"),
               "the hint never named the calendar"

        {:ok, context}
      end
    end
  end
end
