defmodule TodoMe.SettingsMenuFitsShortWindowSpex do
  @moduledoc """
  QA B-312: in a window too short for it, the Settings menu ran off the
  bottom. The last zones and "Save Settings as Default" were drawn past the
  window's edge, and the wheel did nothing, so settings could only be
  saved from a taller window.

  The menu now stops above the status bar with a scrollbar: dragging it
  brings Save into the window, where a press on it saves. (The wheel over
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
  @save_row "icon_menu_settings_menu_save_settings"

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
    scenario "Save Settings as Default, reached by the scrollbar in a 1000×600 window" do
      given_ "a 1000×600 window, with the Settings menu open", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        ViewportResizer.resize(@width, @height)
        Process.sleep(1_200)
        Probes.click_element("icon_menu_settings")
        Process.sleep(500)
        assert wait_for_row(@save_row), "the Settings menu did not open"
        {:ok, context}
      end

      when_ "the menu's scrollbar is dragged to the bottom", context do
        # The bar runs down the panel's right edge. Toggle rows stop short of
        # its lane (216 px); Save, an Item, spans the panel (232 px).
        %{top: y} = wait_for_row("icon_menu_settings_tz:UTC")
        %{left: x, width: w} = wait_for_row(@save_row)
        bar_x = x + w - 5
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
        # 28-px row. Unclamped, that spot is America/New York's row: a zone
        # change, and no file.
        %{left: x, width: w} = wait_for_row("icon_menu_settings_tz:UTC")
        Probes.click(x + w / 2, @height - 53)
        {:ok, context}
      end

      then_ "the settings are saved, and the status bar says so", context do
        assert AppReset.wait_for_text?("Saved settings"),
               "no \"Saved settings\" line: the press inside the window did not reach " <>
                 "Save Settings as Default (zone now #{inspect(AppReset.todos().time_zone)})"

        assert File.read!(@settings_file) =~ ~s("time_zone": "system")
        {:ok, context}
      end
    end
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
