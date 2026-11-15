defmodule TodoMe.ScrollbarSpex do
  @moduledoc """
  The list's scrollbar: visible, draggable, and not a phantom row.

  Written down from the 2026-08-30 hand-QA session that got the bar working
  at all. The bar had been *in the graph* the whole time — state right,
  opacity 255, hit-test finding the thumb — and never painted a pixel: the
  scenic_driver_local leaks a scissored group's clip onto every LATER SIBLING
  in the graph, and the scrollbars are drawn after `scrollable_group/5` at
  exactly the x-range the leaked scissor cuts off. The workaround (an
  explicit scissor on the scrollbar's own group, patched in
  `deps/scenic_widget_contrib`, needs upstreaming) is what this spex pins.

  The assertions use `AppReset.row_owner_at/1` — Scenic's own hit-testing —
  rather than text presence, because the script table holds clipped rows and
  a scrolled list "contains" every title whether or not it moved. What the
  drag must change is *which row your next click lands on*.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 40
  # A fixed point near the top of the list pane, on the rows.
  @probe_point {400, 150}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "The list scrollbar",
    description: "drag the thumb, land somewhere deep; the lane is not a row",
    tags: [:journey, :scrollbar] do
    scenario "dragging the thumb scrolls the list" do
      when_ "the thumb is pressed at the top and dragged down", context do
        AppReset.reset_view!()

        first_owner = AppReset.row_owner_at(@probe_point)
        AppReset.reset_view!()

        {width, _h} = viewport_size()
        x = width - 8

        ScenicMcp.Tools.handle_mouse_down(%{"x" => x, "y" => 130})
        Process.sleep(200)
        Probes.send_mouse_move(x, 430)
        Process.sleep(300)
        ScenicMcp.Tools.handle_mouse_up(%{"x" => x, "y" => 430})
        Process.sleep(400)

        {:ok, Map.put(context, :first_owner, first_owner)}
      end

      then_ "a click at the same screen point now lands on a different, deeper row", context do
        owner = AppReset.row_owner_at(@probe_point)

        assert owner != nil, "nothing owns the probe point after the drag"

        assert owner != context.first_owner,
               "dragging the thumb changed nothing: the same row still owns " <>
                 "#{inspect(@probe_point)} — the scrollbar is decorative"

        # Deeper, specifically — not merely different.
        titles = Enum.map(AppReset.todos().visible, & &1.title)
        before_index = Enum.find_index(titles, fn _t -> false end) || 0
        owner_todo = Enum.find(AppReset.todos().all, &(&1.uuid == owner))
        owner_index = Enum.find_index(titles, &(&1 == owner_todo.title))

        assert owner_index > before_index + 5,
               "the drag moved the list by less than a handful of rows"

        {:ok, context}
      end
    end

    scenario "pressing the bare track pages to that spot" do
      when_ "the track is pressed near the bottom", context do
        AppReset.reset_view!()
        {width, height} = viewport_size()

        ScenicMcp.Tools.handle_mouse_down(%{"x" => width - 8, "y" => height - 80})
        Process.sleep(200)
        ScenicMcp.Tools.handle_mouse_up(%{"x" => width - 8, "y" => height - 80})
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the deep end of the list owns the top of the pane", context do
        owner = AppReset.row_owner_at(@probe_point)
        owner_todo = owner && Enum.find(AppReset.todos().all, &(&1.uuid == owner))

        titles = Enum.map(AppReset.todos().visible, & &1.title)
        owner_index = owner_todo && Enum.find_index(titles, &(&1 == owner_todo.title))

        assert owner_index && owner_index > div(length(titles), 2),
               "a track press near the bottom left the list in its top half " <>
                 "(landed on #{inspect(owner_todo && owner_todo.title)})"

        {:ok, context}
      end
    end

    scenario "the bar is painted, not only hit-testable" do
      when_ "the list is longer than the pane", context do
        AppReset.reset_view!()
        {:ok, path} = TodoMe.TestHelpers.Screenshot.take!("/tmp/spex25_painted.png", 300)
        {:ok, Map.put(context, :path, path)}
      end

      then_ "the lane shows a thumb, not the bare surface (QA B-088)", context do
        # The thumb is {160, 160, 160} at full opacity and at least 30px
        # tall; the surface under it is {48, 51, 62}. The driver's leaked
        # scissor (see the moduledoc) left the lane bare while every drag
        # and hover scenario above still passed.
        {width, height} = viewport_size()
        lit = lane_pixels_brighter_than(context.path, width - 8, 110..(height - 40), 130)

        assert lit >= 30,
               "the scrollbar lane has #{lit} thumb-coloured pixels: the bar " <>
                 "is in the graph but nothing is painted, so a long list " <>
                 "gives no sign of where you are in it"

        {:ok, context}
      end
    end

    scenario "the wheel over the New TODO dialog leaves the list alone" do
      when_ "the wheel turns over the dialog's description and over the dim", context do
        AppReset.reset_view!()
        before = AppReset.row_owner_at(@probe_point)

        Keyboard.type("n")
        assert wait_for(fn -> AppReset.view().dialog == :new_todo end), "n opened no dialog"

        AppReset.scroll_list(-10, x: 840, y: 440)
        AppReset.scroll_list(-10, x: 200, y: 500)

        Keyboard.chord(:key_esc)
        assert wait_for(fn -> AppReset.view().dialog == nil end), "Esc left the dialog open"
        Process.sleep(200)

        {:ok, Map.put(context, :before, before)}
      end

      then_ "the same row is under the probe point (QA B-089)", context do
        owner = AppReset.row_owner_at(@probe_point)
        todo = owner && Enum.find(AppReset.todos().all, &(&1.uuid == owner))

        assert owner == context.before,
               "the wheel scrolled the list behind the modal dialog: closing " <>
                 "it left #{inspect(todo && todo.title)} where the first row was"

        {:ok, context}
      end
    end

    scenario "the hover does not ride away with its row under a resting pointer" do
      when_ "the pointer rests on a row and the wheel turns", context do
        AppReset.reset_view!()

        # The probe must be able to see a hover before its silence means
        # anything: the row under the resting pointer is lit first.
        Probes.send_mouse_move(400, 400)
        Process.sleep(300)
        {:ok, lit} = TodoMe.TestHelpers.Screenshot.take!("/tmp/spex25_lit.png", 100)

        assert hover_colour_present?(lit, 340..420),
               "the probe found no hover fill on the row under the pointer, " <>
                 "so it cannot tell a stale hover from none"

        AppReset.scroll_list(-6, x: 400, y: 400)
        Process.sleep(300)
        {:ok, context}
      end

      then_ "no row above the pointer is highlighted (QA B-090)", context do
        # The row hovered before the turn is now 180px higher. Its fill
        # there would tell the user a click lands on a row it doesn't.
        {:ok, path} = TodoMe.TestHelpers.Screenshot.take!("/tmp/spex25_stale.png", 100)

        refute hover_colour_present?(path, 120..340),
               "the hover fill moved up with its row while the pointer stayed " <>
                 "put, so the highlighted row is not the one under the pointer"

        {:ok, context}
      end
    end

    scenario "hovering the scrollbar does not highlight the row beneath it" do
      when_ "the pointer rests on the bar", context do
        AppReset.reset_view!()
        {width, _h} = viewport_size()

        # Move across a row first so hover state exists, then into the lane.
        Probes.send_mouse_move(400, 150)
        Process.sleep(200)
        Probes.send_mouse_move(width - 8, 150)
        Process.sleep(300)
        {:ok, context}
      end

      then_ "no row is hovered", context do
        # Hover is component-local, so it is asserted the product way: the
        # bar's pixels must not show any row in its hover colour. The hover
        # fill is `Theme.color(:card_hover)` {84, 87, 112}; scan the row band
        # under the pointer for it.
        {:ok, path} = TodoMe.TestHelpers.Screenshot.take!("/tmp/spex25_hover.png", 100)

        refute hover_colour_present?(path, 120..180),
               "resting the pointer on the scrollbar highlighted the row " <>
                 "underneath it, as if the bar were part of the row"

        {:ok, context}
      end
    end
  end

  defp viewport_size do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end

  defp wait_for(fun, tries \\ 20) do
    Enum.any?(1..tries, fn _ -> fun.() || (Process.sleep(50) && false) end)
  end

  # How many pixels down one column are grey and brighter than `floor`.
  defp lane_pixels_brighter_than(path, x, y_range, floor) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.count(y_range, fn y ->
      offset = (y * width + x) * channels
      <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
      r > floor and abs(r - g) < 12 and abs(r - b) < 12
    end)
  end

  # A tiny PNG scan for the hover fill; no image library on the box. A fill
  # spans the row, so more than half the 21 columns on one line must match:
  # a lone match is a title glyph's anti-aliased edge (QA B-177), which sits
  # within the tolerance of the hover colour on the plain card.
  defp hover_colour_present?(path, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.count(100..600//25, fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - 84) < 6 and abs(g - 87) < 6 and abs(b - 112) < 6
      end) >= 11
    end)
  end
end
