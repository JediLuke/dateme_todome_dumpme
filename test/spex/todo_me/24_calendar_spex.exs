defmodule TodoMe.CalendarSpex do
  @moduledoc """
  S3, first half — the calendar view, TodoMe embedding calendex.

  The written-down version of the 2026-08-30 hand-QA: press `c`, see the
  month, see the mark on a day that has a dated TODO, click the day, click
  the entry in the day panel, land in the details pane. Every step was run
  live first — and the very first `c` crash-looped the tools bar
  (`toggle_label(:calendar)` had no clause), which is exactly why the QA
  comes before the spex.

  The geometry helpers duplicate `Calendex.GUI.MonthPane`'s layout constants
  and `CalendarPane.layout/1`'s arithmetic deliberately: the spex clicks
  where the app *should* have drawn a cell, so a layout change that moves
  cells without moving the arithmetic fails here instead of silently
  passing. The grid fills the pane, so the cell size comes from the real
  window rather than a constant.
  """
  use SexySpex

  alias Calendex.Core.Grid
  alias Calendex.GUI.MonthPane
  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @pad 20
  @gap 20
  @min_grid_width 380
  @panel_width 320
  @cell_gap 2
  @header_h 28
  @weekday_h 18
  # The band above the pane (no title bar since T-95 part 2), status bar below.
  @content_top 52
  @status_h 26
  @entry_row_h 28

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()

    # A TODO due *today*: today is on every month's opening grid, so the spex
    # never needs to navigate months to find its mark.
    TodoStore.create_todo(%{title: "Due on the day", description: "calendar fixture"})
    TodoStore.sync()
    todo = Enum.find(TodoStore.sync().all, &(&1.title == "Due on the day"))
    TodoStore.set_due_date(todo.uuid, TodoStore.today())
    TodoStore.sync()
    :ok
  end

  spex "The calendar",
    description: "c opens the month; a day click and an entry click reach the TODO",
    tags: [:journey, :calendar] do
    scenario "c switches to the month view" do
      when_ "c is pressed from the list", context do
        AppReset.reset_view!()
        Probes.send_keys("c", [])
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the view store is in calendar mode and the month is on screen" do
        assert AppReset.wait_for_view(fn view -> view.mode == :calendar end)

        today = AppReset.todos().today
        assert AppReset.wait_for_text?(Grid.title(Grid.for_month(today, today)))

        :ok
      end
    end

    scenario "the dated TODO is reachable through the calendar" do
      when_ "today's cell is clicked", context do
        # The app's today, in its zone — not the UTC clock's.
        today = AppReset.todos().today
        {x, y} = day_cell_point(today)
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, Map.put(context, :today, today)}
      end

      then_ "the day panel lists the TODO due that day", context do
        assert AppReset.wait_for_text?("Due on the day"),
               "clicked today's cell and its due TODO is not in the day panel — " <>
                 "either the mark pipeline (meta+tags → entries) or the day " <>
                 "selection is broken"

        {:ok, context}
      end

      when_ "the entry row is clicked", context do
        {x, y} = entry_row_point(0)
        Probes.click(x, y)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the details pane opens on that TODO", context do
        todo = AppReset.todo!("Due on the day")

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end),
               "clicking the day-panel entry did not open the TODO"

        {:ok, context}
      end
    end

    scenario "a TODO can be put on a day from the calendar" do
      when_ "tomorrow's cell is clicked and the panel's add button pressed", context do
        # The previous scenario left the details pane open, which halves the
        # calendar and moves every cell: close it through the store first.
        ViewStore.close_details()
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        Process.sleep(400)

        tomorrow = Date.add(AppReset.todos().today, 1)
        {x, y} = day_cell_point(tomorrow)
        Probes.click(x, y)
        Process.sleep(500)

        {bx, by} = add_button_point()
        Probes.click(bx, by)
        Process.sleep(700)
        {:ok, Map.put(context, :tomorrow, tomorrow)}
      end

      then_ "the New TODO dialog opens", context do
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
               "the day panel's add button did not open the dialog"

        {:ok, context}
      end

      when_ "a title is typed and Create clicked", context do
        Probes.send_text("Put on the day")
        Process.sleep(300)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record is due on that day, in both spellings", context do
        iso = Date.to_iso8601(context.tomorrow)

        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Put on the day")) do
                   nil -> false
                   todo -> iso in todo.tags and due_date_of(todo) == context.tomorrow
                 end
               end),
               "the dialog opened from the calendar did not carry the day as the due date: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Put on the day")))

        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        {:ok, context}
      end
    end

    scenario "c comes back home" do
      when_ "c is pressed again", context do
        Probes.send_keys("c", [])
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the list is back" do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        assert AppReset.wait_for_text?("Due on the day")
        :ok
      end
    end
  end

  # ── geometry, mirroring MonthPane and CalendarPane.layout/1 on purpose ────

  defp day_cell_point(date) do
    today = AppReset.todos().today
    grid = Grid.for_month(date, today)
    {row, col} = Grid.position_of(grid, date)
    %{grid_width: grid_width, cell_h: cell_h} = pane_layout()

    cell_w = (grid_width - 6 * @cell_gap) / 7
    x = @pad + col * (cell_w + @cell_gap) + cell_w / 2
    y = @content_top + @pad + @header_h + @weekday_h + row * (cell_h + @cell_gap) + cell_h / 2
    {x, y}
  end

  # The panel's rows, mirroring `CalendarPane`: heading at +15, the add
  # button at +28 (28px tall), entries from +70.
  defp entry_row_point(index) do
    %{panel_x: panel_x} = pane_layout()
    {panel_x + @panel_width / 2, @content_top + @pad + 70 + index * @entry_row_h + 12}
  end

  defp add_button_point do
    %{panel_x: panel_x} = pane_layout()
    {panel_x + @panel_width / 2, @content_top + @pad + 28 + 14}
  end

  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        with({:ok, date} <- Date.from_iso8601(iso), do: date, else: (_ -> nil))

      _missing ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil

  # The pane is the whole window minus the bars while no TODO is open.
  defp pane_layout do
    {:ok, %Scenic.ViewPort{size: {width, height}}} = Scenic.ViewPort.info(:main_viewport)
    pane_h = height - @content_top - @status_h
    grid_width = max(width - 2 * @pad - @gap - @panel_width, @min_grid_width)

    %{
      grid_width: grid_width,
      cell_h: MonthPane.cell_height_for(pane_h - 2 * @pad),
      panel_x: @pad + grid_width + @gap
    }
  end
end
