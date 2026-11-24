defmodule TodoMe.MainMenuDayNightSpex do
  @moduledoc """
  Day / Night in the one menu (T-53 part 3c; shell spec §2 "The menu",
  under the heading APPEARANCE; DESIGN.md "Segmented control"). A press on
  Day draws the whole window by day at once, saves the mode, and closes the
  menu; a press on Night puts it back. The checks are the view snapshot,
  the settings file, and one pixel of the band, which is `chrome` in either
  mode: `#1e2029` at night, `#eceef3` by day (DESIGN.md's token table; a
  spex can't read `Theme`).

  The reset puts night back through the store (U-160), so a Day left in the
  shared settings file by a spex that crashed never reddens the next one.

  A double-click on a segment switches once: the switch rebuilds every
  layer, the tools bar's B-224 hold died with it, and the second press
  opened the TODO row under the closed menu (review of 3c-1, 092001).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Png, ViewportResizer}

  @settings_file "/tmp/todome_test_settings.json"
  @night {0x1E, 0x20, 0x29}
  @day {0xEC, 0xEE, 0xF3}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "Day / Night in the one menu",
    description: "the theme mode switched by mouse, drawn at once and saved (T-53 part 3c)",
    tags: [:menubar, :mouse, :theme] do
    scenario "Day draws the window by day and saves it; Night puts it back" do
      given_ "night, the one menu open", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
        assert band_pixel() == @night, "the band is not night's chrome: #{inspect(band_pixel())}"
        open_menu!()
        assert AppReset.wait_for_text?("APPEARANCE"), "the menu has no APPEARANCE heading"
        {:ok, context}
      end

      when_ "Day is pressed", context do
        {x, y} = AppReset.element_point!({:main_menu_theme, :day})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the app is by day, saved, the menu shut, and the band drawn by day", context do
        assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
        assert File.read!(@settings_file) =~ ~r/"theme":\s*"day"/, "Day was not saved"
        assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
        assert wait_for_band(@day), "the band is not day's chrome: #{inspect(band_pixel())}"
        {:ok, context}
      end

      when_ "the menu is opened again and Night is pressed", context do
        Process.sleep(600)
        open_menu!()
        {x, y} = AppReset.element_point!({:main_menu_theme, :night})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the app is at night again, saved, and drawn at night", context do
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the press on Night did not switch"
        assert File.read!(@settings_file) =~ ~r/"theme":\s*"night"/, "Night was not saved"
        assert wait_for_band(@night), "the band is not night's chrome: #{inspect(band_pixel())}"
        {:ok, context}
      end
    end

    scenario "a double-click on Day switches once and opens nothing under the menu" do
      given_ "night, the bare list, the one menu open over the rows", context do
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
        Process.sleep(300)
        cursor = AppReset.todos().cursor
        open_menu!()
        {:ok, Map.put(context, :cursor, cursor)}
      end

      when_ "Day is double-clicked, two real presses 60 ms apart", context do
        {x, y} = AppReset.element_point!({:main_menu_theme, :day})
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the app is by day, and the second press opened no TODO", context do
        assert AppReset.wait_for_view(&(&1.theme == :day)), "the double-click did not switch"
        view = AppReset.view()

        assert view.selected_uuid == nil and view.dialog == nil,
               "the second press opened something under the closed menu: " <>
                 inspect(Map.take(view, [:selected_uuid, :dialog, :focus]))

        assert AppReset.todos().cursor == context.cursor,
               "the second press moved the highlight to the row under the menu"

        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
        {:ok, context}
      end
    end

    scenario "the reset puts night back after a Day left behind (U-160)" do
      given_ "the app switched to day", context do
        ViewStore.set_theme(:day)
        assert AppReset.wait_for_view(&(&1.theme == :day))
        assert wait_for_band(@day), "the band is not day's chrome: #{inspect(band_pixel())}"
        {:ok, context}
      end

      when_ "the spex reset runs", context do
        AppReset.reset_view!()
        {:ok, context}
      end

      then_ "the app is at night, saved, and drawn at night", context do
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
        assert File.read!(@settings_file) =~ ~r/"theme":\s*"night"/, "the reset saved no night"
        assert wait_for_band(@night), "the band is not night's chrome: #{inspect(band_pixel())}"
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

  defp wait_for_band(rgb, tries \\ 20) do
    cond do
      band_pixel() == rgb -> true
      tries == 0 -> false
      true -> Process.sleep(150) && wait_for_band(rgb, tries - 1)
    end
  end

  # The band's bare stretch, halfway between the view switch and + New TODO.
  defp band_pixel do
    {seg_left, seg_top, seg_width, seg_height} = AppReset.element_rect!(:view_seg_calendar)
    {new_left, _top, _width, _height} = AppReset.element_rect!(:new_todo)
    x = round((seg_left + seg_width + new_left) / 2)
    y = round(seg_top + seg_height / 2)
    path = "/tmp/spex370_band.png"
    TodoMe.TestHelpers.Screenshot.take!(path, 200)
    Png.pixel(Png.decode!(path), x, y)
  end
end
