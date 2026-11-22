defmodule TodoMe.WheelOverOpenListSpex do
  @moduledoc """
  An open toolbar list (Filter) or menubar menu, or the one menu behind the
  three dots (T-97), owns the pointer:
  the wheel turned over it leaves the TODO list behind it where it was.

  From QA B-278 (shift 20261016-113001): the toolbar captured the press,
  the hover and the keys while a list was open, but not the wheel, and the
  list pane requests the wheel for the whole window, so the rows slid under
  the motionless open list. B-089 is the same rule under the New TODO
  dialog. Opened by mouse, wheel by real scroll events, and the list's
  position read through Scenic's own hit-testing (`row_owner_at/1`).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 40
  # Right of every toolbar list and menu, on the rows.
  @probe_point {1400, 150}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "The wheel over an open list",
    description: "an open toolbar list or menubar menu keeps the wheel off the rows",
    tags: [:dropdown, :scroll] do
    scenario "the wheel over the open Filter list moves no row" do
      when_ "Filter is opened by mouse and the wheel turns over its options", context do
        AppReset.reset_view!()
        before = AppReset.row_owner_at(@probe_point)
        AppReset.reset_view!()

        {x, y} = AppReset.open_option_point!(:filter_select, 5)
        AppReset.scroll_list(-10, x: round(x), y: round(y))

        Keyboard.chord(:key_esc)
        Process.sleep(300)
        {:ok, Map.put(context, :before, before)}
      end

      then_ "the same row is under the probe point", context do
        assert_same_row!(context.before, "the open Filter list")
        {:ok, context}
      end
    end

    scenario "the wheel over the open one menu moves no row" do
      when_ "the one menu is opened by mouse and the wheel turns over its rows", context do
        AppReset.reset_view!()
        before = AppReset.row_owner_at(@probe_point)
        AppReset.reset_view!()

        AppReset.press_element!(:main_menu_button)
        {x, y} = AppReset.element_point!({:main_menu_row, :edit_todo})
        AppReset.scroll_list(-10, x: round(x), y: round(y))

        Keyboard.chord(:key_esc)
        Process.sleep(300)
        {:ok, Map.put(context, :before, before)}
      end

      then_ "the same row is under the probe point", context do
        assert_same_row!(context.before, "the open one menu")
        {:ok, context}
      end
    end
  end

  defp assert_same_row!(before, over) do
    assert before != nil, "nothing owned #{inspect(@probe_point)} before the wheel"
    owner = AppReset.row_owner_at(@probe_point)
    todo = owner && Enum.find(AppReset.todos().all, &(&1.uuid == owner))

    assert owner == before,
           "the wheel over #{over} scrolled the list behind it: " <>
             "#{inspect(todo && todo.title)} is now where the first row was"
  end
end
