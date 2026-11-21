defmodule TodoMe.SettingsMenuFitsShortWindowSpex do
  @moduledoc """
  QA B-312: in a window too short for it, the Settings menu ran off the
  bottom. The last zones (and "Save Settings as Default", gone since T-96)
  were drawn past the window's edge, and the wheel did nothing, so those
  zones could only be picked from a taller window.

  The menu now stops above the status bar with a scrollbar: dragging it
  brings the last zone into the window, where a press picks it, and the
  pick saves itself (T-96). (The wheel over
  an open menubar menu is still dropped by the bar, B-278's capture: QA
  B-313.)
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @settings_file "/tmp/todome_test_settings.json"
  @width 1000
  @height 600
  @last_zone "Pacific/Honolulu"
  @last_row "icon_menu_settings_tz:Pacific/Honolulu"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    File.rm(@settings_file)
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      File.rm(@settings_file)

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "The Settings menu fits a short window",
    description: "a menu taller than the room is clamped and scrolls by its bar (QA B-312)",
    tags: [:menubar, :resize, :mouse, :qa_b312] do
    scenario "the last zone, reached by the scrollbar in a 1000×600 window" do
      given_ "a 1000×600 window, with the Settings menu open", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        ViewportResizer.resize(@width, @height)
        Process.sleep(1_200)
        open_settings!()
        {:ok, context}
      end

      when_ "the menu's scrollbar is dragged to the bottom", context do
        # The bar runs down the panel's right edge; Toggle rows stop short of
        # its lane (216 px of the panel's 232).
        %{top: y, left: x, width: w} = wait_for_row("icon_menu_settings_tz:UTC")
        bar_x = x + w + 16 - 5
        Probes.send_mouse_move(bar_x, y + 60)
        Process.sleep(100)
        Probes.mouse_down(bar_x, y + 60)
        Process.sleep(80)

        for step <- 1..10 do
          Probes.send_mouse_move(bar_x, y + 60 + step * 40)
          Process.sleep(40)
        end

        Probes.mouse_up(bar_x, y + 460)
        Process.sleep(400)
        {:ok, context}
      end

      when_ "the last row above the status bar is pressed", context do
        # The rows' registered bounds are their unscrolled ones (contrib
        # registers them once), so the press is aimed where the panel's last
        # row is drawn when wound to its end: the status bar's top (26 px
        # above the window's foot), less the panel's padding and half a
        # 28-px row. Unclamped, that spot is an earlier zone's row.
        %{left: x, width: w} = wait_for_row("icon_menu_settings_tz:UTC")
        Probes.click(x + w / 2, @height - 53)
        {:ok, context}
      end

      then_ "the last zone is picked, and saved", context do
        assert AppReset.wait_for_todos(&(&1.time_zone == @last_zone)),
               "the press inside the window did not reach #{@last_zone} " <>
                 "(zone now #{inspect(AppReset.todos().time_zone)})"

        assert File.read!(@settings_file) =~ ~s("time_zone": "#{@last_zone}")
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # A pointer moves onto the icon before it presses, as a person's does. A
  # bare press with the pointer left resting on the band through the resize
  # (where spex 207 leaves it) opens the menu and the bar's first redraw
  # after the resize shuts it again (T-95, builder 20261122-055402).
  #
  # The menu's rows are registered while it is shut, so "open" is read from
  # what is drawn: the zone section's heading, drawn only in the open menu.
  defp open_settings! do
    %{left: x, top: y, width: w, height: h} = wait_for_row("icon_menu_settings")
    Probes.send_mouse_move(x + w / 2, y + h / 2)
    Process.sleep(150)
    Probes.click(x + w / 2, y + h / 2)

    assert AppReset.wait_for_text?("Time zone"), "the Settings menu did not open"
    assert wait_for_row(@last_row), "the Settings menu's last zone is not registered"
  end

  # Rows register under string ids with screen bounds (as spex 32).
  defp wait_for_row(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{} = bounds ->
        bounds

      nil when tries > 0 ->
        Process.sleep(150)
        wait_for_row(row_id, tries - 1)

      nil ->
        nil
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
