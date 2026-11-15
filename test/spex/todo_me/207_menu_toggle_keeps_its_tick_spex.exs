defmodule TodoMe.MenuToggleKeepsItsTickSpex do
  @moduledoc """
  QA B-310: choosing the time zone or the view that is already in force,
  from the menubar, left that menu with no row ticked.

  The Toggle widget flips its own tick on a press, and the bar rebuilt the
  menus only when the zone or the view actually changed, so a press on the
  ticked row (System clock under the system clock, List in the list)
  unticked it for good: the next open said no zone, or no view, was in
  force, while the store still held it.

  The tick is genuinely visual, so it is read off the screen: the inside
  of a ticked row's box is lit by the mark's two strokes, an unticked box's
  inside is the menu's own fill. Rows are found by their registered bounds,
  as in spex 32.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Png, Screenshot}

  @zone_rows ~w(icon_menu_settings_tz:system icon_menu_settings_tz:UTC
                icon_menu_settings_tz:Pacific/Auckland icon_menu_settings_tz:Pacific/Honolulu)

  @view_rows ~w(icon_menu_view_menu_view_list icon_menu_view_menu_view_kanban
                icon_menu_view_menu_view_calendar)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A menu row already in force keeps its tick when pressed",
    description: "re-picking the current zone or view leaves it ticked (QA B-310)",
    tags: [:menubar, :mouse, :qa_b310] do
    scenario "System clock, pressed under the system clock" do
      given_ "the system clock is the zone, and the Settings menu shows it ticked", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)

        open_menu!("icon_menu_settings")
        ticks = ticks!(@zone_rows, "/tmp/spex207_zone_before.png")

        assert ticked(ticks) == ["icon_menu_settings_tz:system"],
               "before any press, the ticked zone rows were #{inspect(ticked(ticks))}"

        {:ok, context}
      end

      when_ "System clock is pressed, and the menu opened again", context do
        click_row!("icon_menu_settings_tz:system")
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        Process.sleep(300)
        open_menu!("icon_menu_settings")
        {:ok, context}
      end

      then_ "System clock is still the one ticked", context do
        ticks = ticks!(@zone_rows, "/tmp/spex207_zone_after.png")

        assert ticked(ticks) == ["icon_menu_settings_tz:system"],
               "after a press on the ticked System clock the ticked zone rows were " <>
                 "#{inspect(ticked(ticks))}, though the zone is still the system clock"

        Probes.send_keys("escape", [])
        {:ok, context}
      end
    end

    scenario "List, pressed in the list" do
      given_ "the list is showing, and the View menu shows List ticked", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)

        open_menu!("icon_menu_view")
        ticks = ticks!(@view_rows, "/tmp/spex207_view_before.png")

        assert ticked(ticks) == ["icon_menu_view_menu_view_list"],
               "before any press, the ticked view rows were #{inspect(ticked(ticks))}"

        {:ok, context}
      end

      when_ "List is pressed, and the menu opened again", context do
        click_row!("icon_menu_view_menu_view_list")
        Process.sleep(300)
        open_menu!("icon_menu_view")
        {:ok, context}
      end

      then_ "List is still the one ticked, and the list still shows", context do
        assert AppReset.view().mode == :list
        ticks = ticks!(@view_rows, "/tmp/spex207_view_after.png")

        assert ticked(ticks) == ["icon_menu_view_menu_view_list"],
               "after a press on the ticked List the ticked view rows were " <>
                 "#{inspect(ticked(ticks))}, though the list is still showing"

        Probes.send_keys("escape", [])
        {:ok, context}
      end
    end
  end

  # ── reading the ticks ─────────────────────────────────────────────────────

  defp ticked(ticks), do: for({id, true} <- ticks, do: id)

  # Each row's box sits 6-18 px into the row, centred on it; its inside is
  # 9×9 px. The mark lights about 19 of those 81 pixels, an empty box none
  # (measured shift 20261017-023001), so 6 is a tick and not anti-aliasing.
  defp ticks!(row_ids, path) do
    bounds = Enum.map(row_ids, &{&1, wait_for_row!(&1)})
    {:ok, _} = Screenshot.take!(path, 150)
    {width, _height, channels, pixels} = Png.decode!(path)

    Enum.map(bounds, fn {id, %{left: left, top: top, height: height}} ->
      cy = trunc(top + height / 2)

      lit =
        for y <- (cy - 4)..(cy + 4), x <- trunc(left + 8)..trunc(left + 16), reduce: 0 do
          n ->
            offset = (y * width + x) * channels
            <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
            if r + g + b > 300, do: n + 1, else: n
        end

      {id, lit >= 6}
    end)
  end

  # ── driving the widget (as spex 32) ───────────────────────────────────────

  defp open_menu!(icon_id) do
    Probes.click_element(icon_id)
    Process.sleep(400)
  end

  defp click_row!(row_id) do
    %{left: x, top: y, width: w, height: h} = wait_for_row!(row_id)
    Probes.click(x + w / 2, y + h / 2)
    Process.sleep(500)
  end

  defp wait_for_row!(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{} = bounds ->
        bounds

      nil when tries > 0 ->
        Process.sleep(150)
        wait_for_row!(row_id, tries - 1)

      nil ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
    end
  end

  defp row_bounds(row_id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if to_string(id) == row_id do
        bounds = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(bounds, "left") || Map.get(bounds, :left),
          top: Map.get(bounds, "top") || Map.get(bounds, :top),
          width: Map.get(bounds, "width") || Map.get(bounds, :width),
          height: Map.get(bounds, "height") || Map.get(bounds, :height)
        }
      end
    end)
  end
end
