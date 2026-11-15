defmodule TodoMe.DoubleClickDateButtonSpex do
  @moduledoc """
  A double-click on a date picker's button opens its calendar and leaves it
  open, in the details pane and in the New TODO dialog.

  From QA B-362 (shift 20261017-195001, C-06 pass 3, mouse): contrib's
  `DatePicker` toggles on every press of its button, so the second press of
  a double-click shut the calendar the first had just opened, and the
  button seemed dead. The family of B-154 (modals), B-156 (menubar icons)
  and B-225 (carets). Parked in `qa/patches/` until the contrib bump that
  carries `qa/patches/B-362-datepicker-double-click-open.diff`.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # A component registers zero-size bounds at its origin (the button's
  # top-left); the button is 170×32, so this is well inside it.
  defp button_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {round(x) + 40, round(y) + 16}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # A person's double-click: two presses 200 ms apart, not the driver's 60.
  defp double_click!({x, y}) do
    Probes.click(x, y)
    Process.sleep(200)
    Probes.click(x, y)
    Process.sleep(600)
  end

  # DatePicker's grid (spex 23, 226): the calendar 2 px under the 32 px
  # button, a 35 + 20 px header, 30 px cells 2 px apart, inset 10, Sunday
  # first. `{bx, by}` is the button's origin. The third row's Wednesday is
  # always in the month shown.
  defp cell_point({bx, by}), do: {bx + 10 + 3 * 32 + 15, by + 32 + 2 + 35 + 20 + 2 * 32 + 15}

  defp cell_date(today) do
    first = Date.beginning_of_month(today)
    grid_start = Date.add(first, -rem(Date.day_of_week(first), 7))
    Date.add(grid_start, 2 * 7 + 3)
  end

  defp origin!(id) do
    {x, y} = button_point!(id)
    {x - 40, y - 16}
  end

  # A write stores a `%Date{}`, a reload an ISO string (see spex 23).
  defp due_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date -> date
      iso when is_binary(iso) -> with {:ok, date} <- Date.from_iso8601(iso), do: date
      _none -> nil
    end
  end

  defp due_of(_todo), do: nil

  spex "A double-clicked date button opens its calendar and keeps it open",
    description: "the second press is the same click, not a request to close",
    tags: [:dates, :details, :new_todo, :double_click, :mouse] do
    scenario "the details pane's Due date button" do
      given_ "\"#{@title}\" open in the details pane", context do
        AppReset.reset!()
        AppReset.click_todo!(@title)
        Process.sleep(700)
        {:ok, context}
      end

      when_ "Due date is double-clicked, then a day in its calendar clicked", context do
        double_click!(button_point!(:due_date))
        {x, y} = cell_point(origin!(:due_date))
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, Map.put(context, :want, cell_date(Date.utc_today()))}
      end

      then_ "the TODO is due that day: the calendar was open to take the click", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and due_of(&1) == context.want))
               end),
               "due: #{inspect(due_of(AppReset.todo!(@title)))}, want #{context.want}: " <>
                 "the second press shut the calendar the first had opened"

        {:ok, context}
      end
    end

    scenario "the New TODO dialog's Due button" do
      given_ "the New TODO dialog with a title typed", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        Process.sleep(200)
        Keyboard.type("Double-clicked due")
        {:ok, context}
      end

      when_ "its Due is double-clicked, a day clicked, and the TODO created", context do
        double_click!(button_point!(:dialog_due_date))
        {x, y} = cell_point(origin!(:dialog_due_date))
        Probes.click(x, y)
        Process.sleep(500)
        Probes.click_element("create_todo")
        {:ok, Map.put(context, :want, cell_date(Date.utc_today()))}
      end

      then_ "the new TODO is due that day", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == "Double-clicked due" and due_of(&1) == context.want)
                 )
               end),
               "created: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Double-clicked due")))}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
