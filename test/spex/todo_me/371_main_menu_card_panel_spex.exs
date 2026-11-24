defmodule TodoMe.MainMenuCardPanelSpex do
  @moduledoc """
  The one menu and its zone list fill `card`, one step above the page they
  open over (T-176, DF-006; DESIGN.md "Menu": "The open list is the
  Dropdown's: `card` … 1 px `line` outline"). They drew `panel`, which is
  the page's `surface`, so Day · Night's `surface` track vanished into the
  menu and only its "on" segment showed.

  The check is the share of each panel's pixels that are `card`: `#30333f`
  at night, `#ffffff` by day (DESIGN.md's token table; a spex can't read
  `Theme`). Text, the divider and Day · Night's track take a part of the
  panel, so the bar is a majority, never every pixel. Before T-176 the share
  was nil at night (`surface` `#262833` everywhere).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Png, ViewportResizer}

  @card_night {0x30, 0x33, 0x3F}
  @card_day {0xFF, 0xFF, 0xFF}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "The menu and its zone list on card",
    description: "the one menu's panel and the zone list fill card, night and day (T-176)",
    tags: [:menubar, :mouse, :theme] do
    scenario "by night: the menu, then the zone list, fill card" do
      given_ "the app at night, the one menu opened by mouse", context do
        enter_mode!(:night)
        open_menu!()
        {:ok, context}
      end

      then_ "most of the menu's panel is card", context do
        assert_card!(:main_menu_panel, @card_night, "the menu's panel")
        {:ok, context}
      end

      when_ "Time zone is pressed", context do
        open_zone_list!()
        {:ok, context}
      end

      then_ "most of the zone list's panel is card", context do
        assert_card!(:main_menu_zone_list, @card_night, "the zone list")
        leave!()
        {:ok, context}
      end
    end

    scenario "by day: the menu, then the zone list, fill card" do
      given_ "the app by day, the one menu opened by mouse", context do
        enter_mode!(:day)
        open_menu!()
        {:ok, context}
      end

      then_ "most of the menu's panel is card", context do
        assert_card!(:main_menu_panel, @card_day, "the menu's panel")
        {:ok, context}
      end

      when_ "Time zone is pressed", context do
        open_zone_list!()
        {:ok, context}
      end

      then_ "most of the zone list's panel is card", context do
        assert_card!(:main_menu_zone_list, @card_day, "the zone list")
        leave!()
        {:ok, context}
      end
    end
  end

  defp enter_mode!(mode) do
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"

    if mode == :day do
      # Let any rebuild the reset started finish first: a switch on top of
      # one still starting kills its list pane (QA 111601's lead on T-53).
      Process.sleep(1_000)
      ViewStore.set_theme(:day)
      assert AppReset.wait_for_view(&(&1.theme == :day)), "the app did not switch to day"
      Process.sleep(1_500)
    end
  end

  defp open_zone_list! do
    {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Europe/London"), "Time zone opened no zone list"
    Process.sleep(300)
  end

  defp leave! do
    Probes.send_keys("escape", [])
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
  end

  defp assert_card!(id, rgb, what) do
    share = wait_for_card(id, rgb)
    assert share > 0.5, "#{what} is #{round(share * 100)}% card, not mostly card"
  end

  defp open_menu! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)
  end

  # A switch's redraw can take seconds under load: poll the share.
  defp wait_for_card(id, rgb, tries \\ 20) do
    share = card_share(id, rgb)

    cond do
      share > 0.5 or tries == 0 -> share
      true -> Process.sleep(250) && wait_for_card(id, rgb, tries - 1)
    end
  end

  # Every pixel inside the panel's outline, two in from it.
  defp card_share(id, {tr, tg, tb}) do
    {left, top, width, height} = AppReset.element_rect!(id)
    path = "/tmp/spex371_panel.png"
    TodoMe.TestHelpers.Screenshot.take!(path, 200)
    png = Png.decode!(path)

    points =
      for x <- round(left + 2)..round(left + width - 3)//2,
          y <- round(top + 2)..round(top + height - 3)//2,
          do: {x, y}

    hits =
      Enum.count(points, fn {x, y} ->
        {r, g, b} = Png.pixel(png, x, y)
        abs(r - tr) < 4 and abs(g - tg) < 4 and abs(b - tb) < 4
      end)

    hits / max(length(points), 1)
  end
end
