defmodule TodoMe.CalendarPanelBesidePaneSpex do
  @moduledoc """
  With the details pane open beside the calendar in a 1200-px window, the
  day panel stays inside the calendar's half: a press on the pane's blank
  space is the pane's, and opens nothing of the calendar's.

  From QA B-308 (shifts 20261017-014001, 20261017-021001): the panel kept
  its 320 px and the grid its 380 px, so in a calendar frame under 760 px
  the panel ran on under the details pane. Its hidden parts still took
  presses: one on blank pane space right of the due-date chip opened the
  New TODO dialog ("+ TODO on this day"), and one under "Subtasks" opened
  the TODO listed in the hidden row. Driven by mouse after a real `c`; the
  outcome read from the view.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @count 12
  # Mirrors `CalendarPane` with the pane closed in a 1200-px window: the
  # 320-px panel starts at 860, its first row 70 px under the pane's
  # padding, under the bars (spex 24, 204).
  @first_row {1020, 108 + 20 + 70 + 12}
  # Blank details-pane space once it is open at 1200×800: right of the
  # due-date chip, and under the "Subtasks" heading.
  @blank_beside_chip {680, 172}
  @blank_under_subtasks {680, 462}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    MemexSeeder.reset!()
    for i <- 1..@count, do: TodoStore.create_todo(%{title: title(i), description: ""})

    assert AppReset.wait_for_todos(&(length(narrow(&1.all)) == @count), 10_000),
           "the #{@count} TODOs were never created"

    today = TodoStore.today()
    for t <- narrow(TodoStore.sync().all), do: TodoStore.set_due_date(t.uuid, today)

    assert AppReset.wait_for_todos(
             &Enum.all?(narrow(&1.all), fn t -> t.meta != [] end),
             10_000
           ),
           "the due dates were never set"

    ViewportResizer.resize(1200, 800)
    Process.sleep(800)
    :ok
  end

  defp title(i), do: "Narrow day #{String.pad_leading("#{i}", 2, "0")}"
  defp narrow(todos), do: Enum.filter(todos, &String.starts_with?(&1.title, "Narrow day"))

  spex "The calendar's day panel stays clear of the details pane",
    description: "presses on blank pane space beside the calendar open nothing of the calendar's",
    tags: [:calendar, :resize] do
    scenario "1200×800, a TODO opened from the day panel" do
      given_ "the calendar on today, and its first TODO opened from the panel", context do
        AppReset.reset_view!()
        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
        assert AppReset.wait_for_text?(title(1)), "today's day panel does not list #{title(1)}"
        uuid = AppReset.todo!(title(1)).uuid
        {x, y} = @first_row
        Probes.click(x, y)

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "the row press opened #{inspect(AppReset.view().selected_uuid)}"

        Process.sleep(500)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "blank pane space right of the due-date chip is pressed", context do
        {x, y} = @blank_beside_chip
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "no New TODO dialog opens", context do
        assert AppReset.view().dialog == nil,
               "a press on the details pane opened #{inspect(AppReset.view().dialog)}"

        {:ok, context}
      end

      when_ "blank pane space under \"Subtasks\" is pressed", context do
        {x, y} = @blank_under_subtasks
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the pane still shows the TODO it had", context do
        selected = AppReset.view().selected_uuid
        opened = Enum.find(TodoStore.sync().all, &(&1.uuid == selected))

        assert selected == context.uuid,
               "a press on the details pane opened #{inspect(opened && opened.title)}"

        {:ok, context}
      end
    end
  end
end
