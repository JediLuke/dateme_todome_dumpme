defmodule TodoMe.MainMenuTimeZoneSpex do
  @moduledoc """
  Time zone in the one menu (T-97 part 2, shell spec §2 "The menu"): the
  row prints the zone in force; a press opens the zone list beside the
  menu; the list stops above the status bar and the wheel scrolls it; a
  press on a zone applies it, saves it (T-96's file) and closes both.

  Shell spec §7 item 5: at 960 × 640 the last zone, Pacific/Honolulu, is
  reached by the wheel. The checks are the store and the settings file;
  the screen only for what the list leaves undrawn.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @settings_file "/tmp/todome_test_settings.json"
  @last_zone "Pacific/Honolulu"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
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

  spex "Time zone in the one menu",
    description: "the zone list beside the menu, scrolled by wheel, a pick saved (T-97 part 2)",
    tags: [:menubar, :resize, :mouse, :time_zone] do
    scenario "at 960×640 the wheel brings Pacific/Honolulu into the list, and a press picks it" do
      given_ "a 960×640 window on the system clock, the one menu open", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        ViewportResizer.resize(960, 640)
        Process.sleep(1_200)
        open_menu!()

        assert AppReset.wait_for_text?("System clock"),
               "the Time zone row does not print the zone"

        {:ok, context}
      end

      when_ "Time zone is pressed", context do
        {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
        Probes.click(x, y)

        assert AppReset.wait_for_text?("Europe/London"),
               "the press on Time zone opened no zone list"

        {:ok, context}
      end

      then_ "the list stops short of the last zone", context do
        refute AppReset.wait_for_text?(@last_zone, 300),
               "#{@last_zone} is drawn in a 640-high window: the list is not capped"

        {:ok, context}
      end

      when_ "the wheel turns down over the list and the last zone is pressed", context do
        {x, y} = AppReset.element_point!({:main_menu_zone, "Europe/London"})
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

      then_ "the zone is in force, saved, and both lists are shut", context do
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == @last_zone end),
               "the press on #{@last_zone} did not apply it"

        assert File.read!(@settings_file) =~ @last_zone,
               "#{@last_zone} was applied but not saved"

        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
        assert AppReset.wait_for_no_text?("Europe/London"), "the pick left the zone list open"
        {:ok, context}
      end

      then_ "the status bar ends with the zone after the date (T-98, shell spec §7 item 4)",
            context do
        assert AppReset.wait_for_text_matching?(~r/^\w+ \d+ \w+ · #{@last_zone}$/),
               "the status bar does not end \" · #{@last_zone}\": " <>
                 inspect(ScenicMcp.Query.rendered_text_list())

        {:ok, context}
      end
    end

    scenario "at 1680 a pick shows in the row, and Esc shuts the menu with its list" do
      given_ "the default window, the menu open on Time zone's list", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_200)
        open_menu!()
        {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
        Probes.click(x, y)
        assert AppReset.wait_for_text?("Europe/Berlin"), "Time zone opened no zone list"
        {:ok, context}
      end

      when_ "Europe/Berlin is pressed and the menu opened again", context do
        {x, y} = AppReset.element_point!({:main_menu_zone, "Europe/Berlin"})
        Probes.click(x, y)

        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == "Europe/Berlin" end),
               "the press on Europe/Berlin did not apply it"

        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
        Process.sleep(500)
        open_menu!()
        {:ok, context}
      end

      then_ "the row prints Europe/Berlin, and Esc shuts the menu and the list", context do
        assert AppReset.wait_for_text?("Europe/Berlin"),
               "the Time zone row does not print the zone in force"

        {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
        Probes.click(x, y)
        assert AppReset.wait_for_text?("Asia/Tokyo"), "Time zone opened no zone list"

        Probes.send_keys("escape", [])
        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "Esc left the menu open"
        assert AppReset.wait_for_no_text?("Asia/Tokyo"), "Esc left the zone list open"

        assert AppReset.todos().time_zone == "Europe/Berlin",
               "Esc changed the zone in force"

        {:ok, context}
      end
    end
  end

  defp open_menu! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)
  end
end
