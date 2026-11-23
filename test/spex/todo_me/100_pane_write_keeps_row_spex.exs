defmodule TodoMe.PaneWriteKeepsRowSpex do
  @moduledoc """
  QA B-175 / Q-037 (shift 20261015-010001): an edit in the details pane that
  re-sorts the open TODO moved its row off screen, and the list stayed put,
  so the highlighted row was simply gone.

  The user's answer then: scroll just enough to bring its row back; if the
  write takes it out of the filtered list, don't scroll, and say so on the
  status line.

  T-160 (Luke, 2026-11-23, INBOX U-155) replaces the first half: the row
  still moves at once, but the list stays where it was, so a triage goes on
  down the list from the place the TODO left. The second half stands.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 60
  @gone "The TODO you are viewing is no longer visible with the current filters"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "A write in the pane re-sorts the open TODO's row and leaves the list where it was",
    description: "a re-sorted row moves, the scroll stays; a row the filter drops is announced",
    tags: [:list, :scroll, :details, :sort, :mouse] do
    scenario "lowering the priority under Priority (high first) leaves the list where it was" do
      given_ "a P1 row opened from mid-screen under Priority (high first)", context do
        AppReset.reset_view!()
        TodoStore.set_sort(:priority_high)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :priority_high end)

        AppReset.scroll_list(10)
        {x, y} = AppReset.row_point(4)
        uuid = AppReset.row_owner_at({x, round(y)})
        assert is_binary(uuid), "the click at row 4 opened nothing"

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "the clicked row's pane did not open"

        todos = AppReset.todos()
        assert AppReset.priority_of(Enum.find(todos.all, &(&1.uuid == uuid))) == 1

        # The rows either side of the open one, and where each is drawn.
        index = Enum.find_index(todos.rows, &(&1.uuid == uuid))
        above = title_at(todos, index - 1)
        below = title_at(todos, index + 1)
        open_y = AppReset.row_y!(title_of(todos, uuid))

        {:ok,
         Map.merge(context, %{
           uuid: uuid,
           index: index,
           above: above,
           above_y: AppReset.row_y!(above),
           below: below,
           open_y: open_y
         })}
      end

      when_ "its Priority is set to P13 in the pane", context do
        # No priority, P1, P2, P3, P5, P8, P13, …
        AppReset.choose_option!(:priority_select, 6)

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 AppReset.priority_of(todo) == 13
               end),
               "the pane's Priority dropdown did not store P13"

        Process.sleep(500)
        {:ok, context}
      end

      then_ "its row has left its place, the list has not scrolled, and the pane still shows it",
            context do
        refute AppReset.wait_for_text?(@gone, 600),
               "a TODO still in the list was announced as gone"

        todos = AppReset.todos()
        assert todos.cursor == context.uuid
        assert ViewStore.sync().selected_uuid == context.uuid, "the pane let go of the TODO"

        assert Enum.find_index(todos.rows, &(&1.uuid == context.uuid)) > context.index + 1,
               "P13 did not re-sort the open TODO down the list"

        assert AppReset.row_y!(context.above) == context.above_y,
               "the row above the open one moved: the list scrolled after the re-sorted row"

        assert AppReset.row_y!(context.below) == context.open_y,
               "the row below the open one did not move up into its place"

        {:ok, context}
      end

      when_ "the place the TODO left is pressed", context do
        Process.sleep(600)
        AppReset.click_todo!(context.below)
        {:ok, context}
      end

      then_ "the row under the pointer opens", context do
        below = AppReset.todo!(context.below).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == below)),
               "the press on #{context.below} did not open it " <>
                 "(open: #{inspect(ViewStore.sync().selected_uuid)})"

        assert AppReset.row_y!(context.below) == context.open_y,
               "the press scrolled the list"

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end

    scenario "completing the open TODO under Active says it has left the list" do
      given_ "Active, Due date (soonest), and the overdue Fix the leaking tap open", context do
        AppReset.reset_view!()
        # The sort puts the overdue tap on the first screen, above the bulk rows.
        TodoStore.set_filter(:active)
        TodoStore.set_sort(:due_soonest)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :active and todos.sort == :due_soonest
               end)

        # The last scenario's pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.click_todo!("Fix the leaking tap")
        uuid = AppReset.todo!("Fix the leaking tap").uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "clicking the row did not open its pane (open: " <>
                 "#{inspect(ViewStore.sync().selected_uuid)}, tap #{uuid}, rows: " <>
                 "#{inspect(Enum.map(Enum.take(AppReset.todos().visible, 3), & &1.title))})"

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the pane's Complete is pressed", context do
        Process.sleep(500)
        AppReset.click_element_at!(:complete_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && to_string(todo.status) == "done"
               end),
               "the pane's Complete did not complete the TODO"

        {:ok, context}
      end

      then_ "the status line says so, and the pane still shows the TODO", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: @gone}, view.status_message)
               end),
               "no status line said the open TODO left the filtered list " <>
                 "(status: #{inspect(ViewStore.sync().status_message)})"

        assert ViewStore.sync().selected_uuid == context.uuid
        refute Enum.any?(AppReset.todos().visible, &(&1.uuid == context.uuid))

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end

    # QA B-179: the confirm's own line came first and B-175's replaced it.
    scenario "Complete all under Active keeps its own line and adds the note" do
      given_ "Active, Title Z-A, and Old idea open with one subtask typed in", context do
        AppReset.reset_view!()
        # Sort first: `reset_view!` leaves the cursor nil, and the first
        # requery puts it on row 1. Filtering first put it on "Bulk row 001",
        # which Title Z-A then chased to the list's end, where
        # `click_todo!`'s rows aren't (QA B-180).
        TodoStore.set_sort(:title_desc)
        TodoStore.set_filter(:active)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :active and todos.sort == :title_desc
               end)

        # The last scenario's pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.click_todo!("Old idea")
        uuid = AppReset.todo!("Old idea").uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "clicking Old idea did not open its pane (open: " <>
                 "#{inspect(ViewStore.sync().selected_uuid)}, rows: " <>
                 "#{inspect(Enum.map(Enum.take(AppReset.todos().visible, 7), & &1.title))})"

        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("Spex 100 step")
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Spex 100 step"))
               end),
               "Enter in the subtask field made no subtask"

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the pane's Complete is pressed, then Complete all", context do
        Process.sleep(500)
        AppReset.click_element_at!(:complete_todo)

        assert AppReset.wait_for_on_screen?([
                 :confirm_complete_no,
                 :confirm_complete_one,
                 :confirm_complete_all
               ]),
               "Complete on a parent with an open subtask did not ask"

        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_all)

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && to_string(todo.status) == "done"
               end),
               "Complete all did not complete Old idea"

        {:ok, context}
      end

      then_ "the line says what was completed, and that it left the list", context do
        expected =
          ~s(Completed "Old idea" and 1 subtask; it is no longer visible with the current filters)

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: ^expected}, view.status_message)
               end),
               "the status line lost one of its halves " <>
                 "(status: #{inspect(ViewStore.sync().status_message)})"

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end
  end

  # As spex 45: the field's registered origin is pane-local until the pane
  # has been placed once.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 52}, else: {x, y}
    {sx + 120, sy + 16}
  end

  defp title_of(todos, uuid), do: Enum.find_value(todos.all, &(&1.uuid == uuid && &1.title))
  defp title_at(todos, index), do: title_of(todos, Enum.at(todos.rows, index).uuid)
end
