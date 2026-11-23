defmodule TodoMe.MainMenuGreyRowAndScrimSpex do
  @moduledoc """
  The one menu behind the three dots (T-97 part 1a): a grey row is never
  lit under the pointer, while a live one is, and under a dialog's scrim a
  press on the dots opens nothing. Like any press on New TODO's scrim it
  closes the dialog and parks the draft (shell spec §4, U-154; Q-006).

  T-42 (DESIGN.md "Menu"): a row that would do nothing is drawn
  `text_faint`, takes no hover fill and ignores its press, so it never
  looks pressable. Shell spec §3 and §7 item 7: nothing in the band answers
  under a dialog. The check for the hover is the screen, since a hover is
  only visual.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, Screenshot}

  @draft "Parked under the dots"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The one menu's grey rows and the dots under a dialog",
    tags: [:menubar, :hover, :mouse] do
    scenario "with no TODO highlighted, Open is grey and stays unlit under the pointer" do
      given_ "the one menu is open over a list with no cursor", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)

        assert AppReset.wait_for_text?("NO TODO HIGHLIGHTED"),
               "the one menu did not open with no TODO highlighted"

        Process.sleep(500)
        {:ok, context}
      end

      when_ "the pointer rests on Open, then on Keyboard shortcuts", context do
        grey = AppReset.element_rect!({:main_menu_row, :open_details})
        {x, y} = AppReset.element_point!({:main_menu_row, :open_details})
        Probes.send_mouse_move(x, y)
        Process.sleep(400)
        {:ok, grey_shot} = Screenshot.take!("/tmp/spex350_grey.png", 100)

        live = AppReset.element_rect!({:main_menu_row, :help})
        {x, y} = AppReset.element_point!({:main_menu_row, :help})
        Probes.send_mouse_move(x, y)
        Process.sleep(400)
        {:ok, live_shot} = Screenshot.take!("/tmp/spex350_live.png", 100)

        {:ok,
         Map.merge(context, %{grey: grey, grey_shot: grey_shot, live: live, live_shot: live_shot})}
      end

      then_ "the live row wears the hover fill and the grey row does not", context do
        assert lit?(context.live_shot, context.live),
               "Keyboard shortcuts is not lit under the pointer: the check cannot see a hover"

        refute lit?(context.grey_shot, context.grey),
               "the grey Open row is lit under the pointer, as if it could be pressed"

        {x, y} = AppReset.element_point!({:main_menu_row, :open_details})
        Probes.click(x, y)
        Process.sleep(400)

        assert AppReset.view().dialog == nil and AppReset.view().selected_uuid == nil,
               "a press on the grey Open row did something: " <>
                 inspect(Map.take(AppReset.view(), [:dialog, :selected_uuid]))

        assert AppReset.wait_for_text?("NO TODO HIGHLIGHTED", 500),
               "a press on the grey Open row shut the menu"

        Probes.send_keys("escape", [])
        assert AppReset.wait_for_no_text?("NO TODO HIGHLIGHTED"), "Esc left the one menu open"
        {:ok, context}
      end
    end

    scenario "under New TODO's scrim the dots open nothing and park the draft" do
      given_ "the New TODO dialog is open with a typed title", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "the press on New TODO did not open its dialog"

        Process.sleep(400)
        Keyboard.type(@draft)
        assert AppReset.wait_for_text?(@draft), "the dialog's title did not take the typing"
        # Past the dialog's opening-press guard (500 ms after it opens, a
        # scrim press is taken for the opening double-click and ignored):
        # this press must be read as the press it is.
        Process.sleep(700)
        {:ok, context}
      end

      when_ "the three dots are pressed", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "no menu opened, and the dialog closed as any scrim press closes it", context do
        refute AppReset.wait_for_text?("Keyboard shortcuts", 300),
               "the dots opened the one menu under the New TODO dialog"

        assert AppReset.wait_for_view(&(&1.dialog == nil)),
               "the press on the dots left the dialog up: #{inspect(AppReset.view().dialog)}"

        refute Enum.any?(AppReset.todos().all, &(&1.title == @draft)),
               "the press on the dots created the draft"

        {:ok, context}
      end

      then_ "the draft was parked: New TODO brings it back and Create writes it", context do
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "the second press on New TODO did not open its dialog"

        Process.sleep(500)
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @draft))
               end),
               "the draft did not come back after the press on the dots: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # More than half the sample columns on the row's upper and lower bands
  # (clear of the label's glyphs) match `Theme.color(:card_hover)`
  # {54, 58, 71} (night), as spex 202 reads a card's hover.
  defp lit?(path, {left, top, width, height}) do
    {png_width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)
    xs = Enum.to_list(round(left + 6)..round(left + width - 6)//12)

    Enum.any?([round(top + 3), round(top + height - 4)], fn y ->
      Enum.count(xs, fn x ->
        offset = (y * png_width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - 54) < 6 and abs(g - 58) < 6 and abs(b - 71) < 6
      end) > div(length(xs), 2)
    end)
  end
end
