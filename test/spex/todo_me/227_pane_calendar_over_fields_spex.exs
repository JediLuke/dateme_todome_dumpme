defmodule TodoMe.PaneCalendarOverFieldsSpex do
  @moduledoc """
  The details pane's open Planned calendar is drawn over the subtask fields,
  not under them.

  From QA B-337 (shift 20261017-083001, beside B-336): at 1280×700 the
  calendar's last row lies over "+ add a subtask…" and "↳ make subtask of…",
  and both fields painted over its days, because `pickers/6` added the two
  DatePickers before the three TextFields. Presses still reached the
  calendar; the days just could not be seen.

  Since the title bar went (T-95 part 2) the pane starts 56 px higher while
  its foot stays put, so the window is 1280×644: the subtask fields sit
  268 px under the Planned control there, inside the calendar's last row
  (249–277), as they did at 1280×700 before.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Screenshot, ViewportResizer}

  @title "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  # A field's on-screen rect. A component registers zero-size bounds at its
  # origin, and `hover_element/1` returns that origin on screen (pane
  # elements register pane-local bounds), so the width comes from the caller:
  # the subtask field is 240 px, and "make subtask of…" at least 40.
  defp screen_rect!(id, width) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y, x + width, y + 32}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # DatePicker's grid (see spex 23 and 226): the calendar 2 px under the
  # 32 px control, a 35 + 20 px header, 30 px cells 2 px apart, inset 10.
  defp cell_rect({ox, oy}, row, col) do
    left = ox + 10 + col * 32
    top = oy + 32 + 2 + 35 + 20 + row * 32
    {left, top, left + 30, top + 30}
  end

  defp pixel({width, _height, channels, pixels}, {x, y}) do
    offset = (round(y) * width + round(x)) * channels
    <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
    {r, g, b}
  end

  defp inside?({x, y}, {l, t, r, b}), do: x >= l and x <= r and y >= t and y <= b

  spex "The pane's open calendar is drawn over the subtask fields",
    description: "a last-row day under a field shows the day's cell, not the field",
    tags: [:dates, :details, :resize, :visual] do
    scenario "at 1280×644, Planned open over \"+ add a subtask…\" and \"↳ make subtask of…\"" do
      given_ "a 1280×644 window and \"#{@title}\" open with its Planned calendar down",
             context do
        ViewportResizer.resize(1280, 644)
        Process.sleep(1_200)
        AppReset.reset!()
        AppReset.click_todo!(@title)
        Process.sleep(700)
        origin = AppReset.click_element_at!(:planned_date)
        Process.sleep(800)
        {:ok, Map.put(context, :origin, origin)}
      end

      when_ "the screen is captured", context do
        {:ok, path} = Screenshot.take!("/tmp/spex227_calendar.png", 100)
        {:ok, Map.put(context, :png, TodoMe.TestHelpers.Png.decode!(path))}
      end

      then_ "the last-row days over both fields look like the uncovered ones", context do
        for {field, width} <- [subtask_field: 240, parent_pick_field: 40] do
          field_rect = screen_rect!(field, width)
          {_fl, field_top, _fr, _fb} = field_rect

          # A last-row cell the field overlaps, and a strip 3 px inside its
          # left edge (no digit there) from the field's top border down to
          # the cell's foot. The field's fill is close to an out-of-month
          # cell's, so it is the border row that shows which is on top.
          {covered_col, x, ys} =
            Enum.find_value(0..6, fn col ->
              {l, _t, _r, b} = cell_rect(context.origin, 5, col)
              ys = round(field_top)..(round(b) - 2)//1

              if inside?({l + 3, field_top}, field_rect) and Enum.count(ys) > 0,
                do: {col, l + 3, ys}
            end) || raise "no last-row cell lies over #{inspect(field)} (#{inspect(field_rect)})"

          # The same strip in an uncovered cell of that row (they share a fill).
          clear_col = Enum.find([3, 2, 4], &(&1 != covered_col))
          {cl, _t, _r, _b} = cell_rect(context.origin, 5, clear_col)
          {cov_l, _t2, _r2, _b2} = cell_rect(context.origin, 5, covered_col)
          clear_x = cl + (x - cov_l)

          refute inside?({clear_x, field_top}, field_rect)

          for y <- ys do
            {r1, g1, b1} = covered = pixel(context.png, {x, y})
            {r2, g2, b2} = clear = pixel(context.png, {clear_x, y})

            assert abs(r1 - r2) <= 6 and abs(g1 - g2) <= 6 and abs(b1 - b2) <= 6,
                   "the calendar's day at #{inspect({x, y})} shows #{inspect(covered)}, " <>
                     "an uncovered day #{inspect(clear)}: #{inspect(field)} is drawn " <>
                     "over the calendar"
          end
        end

        {:ok, context}
      end
    end
  end
end
