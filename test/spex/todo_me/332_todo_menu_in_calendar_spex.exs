defmodule TodoMe.TodoMenuInCalendarSpex do
  @moduledoc """
  In Calendar view the TODO menu's cursor rows do nothing, as the keys don't
  (spex 203): they would act on the list's cursor, which the calendar doesn't
  show.

  From QA F-009 (T-74, shift 20261120-171401): with the list's cursor on
  "Cancelled thing", `c`, then the one menu → "Complete / reopen" marked it Done
  over an unchanged month, and "Delete TODO" offered to delete it. The rows
  are clicked by their registered bounds; the check is the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @rows [:toggle_complete, :delete_todo, :open_details, :edit_todo]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  defp statuses(todos), do: Map.new(todos.all, &{&1.title, &1.status})

  spex "The TODO menu in the calendar",
    description: "Complete, Delete, Open and Edit leave the hidden cursor's TODO alone",
    tags: [:calendar, :menubar] do
    scenario "the list's cursor on \"Cancelled thing\", then the calendar" do
      given_ "the cursor on \"Cancelled thing\" and `c` for the calendar", context do
        AppReset.reset!()
        AppReset.reset_view!()
        cancelled = AppReset.todo!("Cancelled thing")
        TodoStore.set_cursor(cancelled.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == cancelled.uuid))

        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
        TodoStore.sync()
        {:ok, Map.merge(context, %{cursor: cancelled.uuid, before: AppReset.todos()})}
      end

      when_ "each cursor row of the TODO menu is clicked", context do
        # An inert row leaves the menu open, and a shut menu's rows stay
        # registered, so its state can't be read: it is opened for each row
        # and shut by a press on the band's bare right end, harmless either way.
        for row <- @rows do
          open_todo_menu!()
          click_row!(row)
          Process.sleep(300)
          TodoStore.sync()
          ViewStore.sync()
          view = AppReset.view()

          assert view.dialog == nil,
                 "#{row} opened #{inspect(view.dialog)} over the calendar (QA F-009)"

          assert view.selected_uuid == nil, "#{row} opened a TODO in the calendar"
          assert view.mode == :calendar, "#{row} left the calendar"
          shut_menu()
        end

        {:ok, context}
      end

      then_ "no status changed and the store did not move (QA F-009)", context do
        after_ = AppReset.todos()

        assert statuses(after_) == statuses(context.before),
               "a menu row changed a status in the calendar: " <>
                 inspect(statuses(after_) |> Enum.reject(&(&1 in statuses(context.before))))

        assert AppReset.todo!("Cancelled thing").status == "cancelled"
        assert after_.revision == context.before.revision, "the TODO snapshot moved"
        assert after_.cursor == context.cursor

        view = AppReset.view()
        assert view.mode == :calendar and view.dialog == nil and view.selected_uuid == nil
        {:ok, context}
      end

      and_ "back in the list, Complete / reopen acts on the cursor as before", context do
        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :list)), "`c` no longer leaves the calendar"
        open_todo_menu!()
        click_row!(:toggle_complete)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.cursor and &1.status == "done"))
               end),
               "Complete / reopen no longer completes the cursor's TODO in the list"

        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # The TODO rows live in the one menu behind the band's three dots (T-97).
  defp open_todo_menu! do
    AppReset.press_element!(:main_menu_button)
    Process.sleep(400)
    AppReset.element_rect!({:main_menu_row, :open_details})
  end

  # The band's bare stretch between the view switch and + New TODO, found
  # from their bounds (T-97 2b-2c put + New TODO where a fixed (1580, 26)
  # used to be bare): nothing there takes a press, so it only shuts the
  # menu.
  defp shut_menu do
    {seg_left, seg_top, seg_width, seg_height} = AppReset.element_rect!(:view_seg_calendar)
    {new_left, _top, _width, _height} = AppReset.element_rect!(:new_todo)
    Probes.click((seg_left + seg_width + new_left) / 2, seg_top + seg_height / 2)
    Process.sleep(300)
  end

  defp click_row!(row) do
    AppReset.press_element!({:main_menu_row, row})
    Process.sleep(300)
  end
end
