defmodule TodoMe.MenuToggleKeepsItsTickSpex do
  @moduledoc """
  QA B-310: choosing the time zone or the view that is already in force,
  from the menubar, left that menu with no row ticked.

  The Toggle widget flips its own tick on a press, and the bar rebuilt the
  menus only when the zone or the view actually changed, so a press on the
  ticked row (System clock under the system clock, List in the list)
  unticked it for good: the next open said no zone, or no view, was in
  force, while the store still held it.

  Since T-97 part 2 the zones are the one menu's zone list, which draws the
  check from the store rather than flipping a widget's own; this spex holds
  it there. The tick is genuinely visual, so it is read off the screen: a
  ticked row's check lights the pixels near its left edge, an unticked
  row's are the list's own fill. Zones are found by their ids
  (`{:main_menu_zone, zone}`), as in spex 32 and 352.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Png, Screenshot}

  @zone_rows [:system, "UTC", "Pacific/Auckland", "Pacific/Honolulu"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A menu row already in force keeps its tick when pressed",
    description:
      "re-picking the current zone leaves it ticked; the lit List segment keeps the list (QA B-310)",
    tags: [:menubar, :mouse, :qa_b310] do
    scenario "System clock, pressed under the system clock" do
      given_ "the system clock is the zone, and the zone list shows it ticked", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)

        open_zone_list!()
        ticks = ticks!(@zone_rows, "/tmp/spex207_zone_before.png")

        assert ticked(ticks) == [:system],
               "before any press, the ticked zone rows were #{inspect(ticked(ticks))}"

        {:ok, context}
      end

      when_ "System clock is pressed, and the menu opened again", context do
        {x, y} = AppReset.element_point!({:main_menu_zone, :system})
        Probes.click(x, y)
        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
        assert AppReset.todos().time_zone == :system
        Process.sleep(300)
        open_zone_list!()
        {:ok, context}
      end

      then_ "System clock is still the one ticked", context do
        ticks = ticks!(@zone_rows, "/tmp/spex207_zone_after.png")

        assert ticked(ticks) == [:system],
               "after a press on the ticked System clock the ticked zone rows were " <>
                 "#{inspect(ticked(ticks))}, though the zone is still the system clock"

        Probes.send_keys("escape", [])
        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "Esc left the menu open"
        {:ok, context}
      end
    end

    # T-95 part 1b-2 took the view rows out of the View menu and T-97 part
    # 1b took the View menu away: the band's switch is the one place a view
    # is chosen, so there is no view tick to lose. The same press now lands
    # on the switch's lit segment.
    scenario "List, pressed in the list" do
      given_ "the list is showing", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        {:ok, context}
      end

      when_ "List is pressed on the band's switch", context do
        AppReset.press_element!(:view_seg_list)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the list still shows", context do
        assert AppReset.view().mode == :list
        {:ok, context}
      end
    end
  end

  # ── reading the ticks ─────────────────────────────────────────────────────

  defp ticked(ticks), do: for({id, true} <- ticks, do: id)

  # The check starts 11 px into the zone's row, centred on it, and runs
  # down 4 px and up 9 (`MainMenu.draw_zone_list/6`); the 9×9 window from 8
  # to 16 px in holds most of its first stroke. The row's fill (`:clear`, or
  # `card_hover` under the pointer) lights none of it, so 6 is a tick and
  # not anti-aliasing.
  defp ticks!(zones, path) do
    bounds = Enum.map(zones, &{&1, AppReset.element_rect!({:main_menu_zone, &1})})
    {:ok, _} = Screenshot.take!(path, 150)
    {width, _height, channels, pixels} = Png.decode!(path)

    Enum.map(bounds, fn {zone, {left, top, _width, height}} ->
      cy = trunc(top + height / 2)

      lit =
        for y <- (cy - 4)..(cy + 4), x <- trunc(left + 8)..trunc(left + 16), reduce: 0 do
          n ->
            offset = (y * width + x) * channels
            <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
            if r + g + b > 300, do: n + 1, else: n
        end

      {zone, lit >= 6}
    end)
  end

  # ── driving the one menu (as spex 32 and 352) ─────────────────────────────

  defp open_zone_list! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Europe/London"), "Time zone opened no zone list"
    Process.sleep(300)
  end
end
