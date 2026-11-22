defmodule TodoMe.SettingsMenuFitsShortWindowSpex do
  @moduledoc """
  QA B-312: in a window too short for it, the Settings menu ran off the
  bottom. The last zones (and "Save Settings as Default", gone since T-96)
  were drawn past the window's edge, and the wheel did nothing, so those
  zones could only be picked from a taller window.

  Since T-97 part 2 the zones are the one menu's zone list, which stops
  above the status bar in whole rows and scrolls by the wheel. In a
  1000×600 window (shorter than spex 352's 960×640) the wheel brings the
  last zone into the list, where a press picks it, and the pick saves
  itself (T-96). Zones are found by their ids, not by a pixel sum.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @settings_file "/tmp/todome_test_settings.json"
  @width 1000
  @height 600
  @last_zone "Pacific/Honolulu"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    File.rm(@settings_file)
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      TodoStore.set_time_zone(:system)
      File.rm(@settings_file)

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "The zone list fits a short window",
    description: "a zone list taller than the room is capped and scrolls by the wheel (QA B-312)",
    tags: [:menubar, :resize, :mouse, :qa_b312, :time_zone] do
    scenario "the last zone, reached by the wheel in a 1000×600 window" do
      given_ "a 1000×600 window, with the one menu's zone list open", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        ViewportResizer.resize(@width, @height)
        Process.sleep(1_200)

        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.send_mouse_move(x, y)
        Process.sleep(150)
        Probes.click(x, y)
        assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"

        {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
        Probes.click(x, y)
        assert AppReset.wait_for_text?("Europe/London"), "Time zone opened no zone list"
        {:ok, context}
      end

      then_ "the list stops short of the last zone", context do
        refute AppReset.wait_for_text?(@last_zone, 300),
               "#{@last_zone} is drawn in a #{@height}-high window: the list is not capped"

        {_left, top, _width, height} = AppReset.element_rect!(:main_menu_zone_list)

        assert top + height <= @height - 26,
               "the zone list ends at y #{top + height}, over the status bar of a " <>
                 "#{@height}-high window"

        {:ok, context}
      end

      when_ "the wheel turns down over the list and the last zone is pressed", context do
        {x, y} = AppReset.element_point!({:main_menu_zone, "UTC"})
        Probes.send_mouse_move(x, y)
        Process.sleep(100)
        Probes.send_scroll(0, -5, x, y)

        assert AppReset.wait_for_text?(@last_zone),
               "the wheel did not bring #{@last_zone} into the list"

        Process.sleep(200)
        {x, y} = AppReset.element_point!({:main_menu_zone, @last_zone})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the last zone is picked, and saved", context do
        assert AppReset.wait_for_todos(&(&1.time_zone == @last_zone)),
               "the press inside the window did not reach #{@last_zone} " <>
                 "(zone now #{inspect(AppReset.todos().time_zone)})"

        assert File.read!(@settings_file) =~ ~s("time_zone": "#{@last_zone}")
        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
