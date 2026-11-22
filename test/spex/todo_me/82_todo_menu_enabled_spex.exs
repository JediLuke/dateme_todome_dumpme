defmodule TodoMe.TodoMenuEnabledSpex do
  @moduledoc """
  QA B-042 (shift 20261014-103001): with no TODO under the cursor (a search
  that matches nothing), the TODO menu's Open, Edit, Complete and Delete
  rows looked exactly as live as New TODO, and a click on one closed the
  menu and did nothing at all. Since T-97 those rows are in the one menu
  behind the band's three dots, `:main_menu_button`.

  Greyed is a pixel fact, so it is read from a screenshot: the row label's
  brightest pixel, against Keyboard shortcuts' in the same menu (always
  live). The search is typed with real keys; the rows are pressed by id.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, Png}

  @shot "/tmp/todome_spex_82_menu.png"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The one menu with nothing under the cursor",
    description: "rows that would do nothing are greyed and inert, and come back with a cursor",
    tags: [:menubar, :cursor] do
    scenario "a search that matches nothing" do
      given_ "a search with no matches, so the list is empty and no cursor", context do
        AppReset.reset_view!()
        Keyboard.type("/")

        assert AppReset.wait_for_view(fn view -> view.focus == :search end),
               "/ didn't focus search"

        Keyboard.type("zqxv")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "zqxv" and todos.visible == [] and todos.cursor == nil
               end),
               "the search did not empty the list"

        {:ok, context}
      end

      when_ "the TODO menu is opened", context do
        open_todo_menu!()
        {:ok, context}
      end

      then_ "Open, Edit, Mark done and Delete are grey; Keyboard shortcuts is not", context do
        TodoMe.TestHelpers.Screenshot.take!(@shot, 400)
        live = brightest(@shot, row_bounds!(:help))

        for row <- [:open_details, :edit_todo, :toggle_complete, :delete_todo] do
          bright = brightest(@shot, row_bounds!(row))

          assert bright <= 175 and live >= 210,
                 "#{row} is drawn as bright as a live row (#{bright}; Keyboard shortcuts #{live})"
        end

        {:ok, context}
      end

      and_ "a press on Open opens nothing, and the menu stays", context do
        click_row!(:open_details)
        Process.sleep(300)
        view = AppReset.view()
        assert view.selected_uuid == nil and view.dialog == nil, "Open did something"
        assert row_bounds!(:open_details), "a grey row closed the menu"
        AppReset.dismiss_overlays()
        {:ok, context}
      end
    end

    scenario "the search cleared, so the cursor is back" do
      given_ "the list showing again, with a cursor", context do
        # The reset clears the search and leaves the cursor unset; `j` puts it
        # on the first row, as it would for a person.
        AppReset.reset_view!()
        Keyboard.type("j")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.visible != [] and todos.cursor != nil
               end),
               "the list has no cursor"

        {:ok, Map.put(context, :cursor, AppReset.todos().cursor)}
      end

      when_ "Open is chosen from the one menu", context do
        open_todo_menu!()
        TodoMe.TestHelpers.Screenshot.take!(@shot, 400)
        bright = brightest(@shot, row_bounds!(:open_details))
        assert bright >= 210, "Open is still grey (#{bright}) with a cursor"
        click_row!(:open_details)
        {:ok, context}
      end

      then_ "the TODO under the cursor opens", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.cursor end),
               "Open didn't open the cursor's TODO"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  defp open_todo_menu! do
    AppReset.press_element!(:main_menu_button)
    Process.sleep(400)
    row_bounds!(:open_details)
  end

  defp click_row!(row) do
    AppReset.press_element!({:main_menu_row, row})
    Process.sleep(300)
  end

  defp row_bounds!(row) do
    {left, top, width, height} = AppReset.element_rect!({:main_menu_row, row})
    %{left: round(left), top: round(top), width: round(width), height: round(height)}
  end

  # The brightest channel in the label's half of the row: the shortcut on the
  # right and the antialiased edges don't decide it, the glyphs' cores do.
  defp brightest(path, %{left: x, top: y, width: w, height: h}) do
    {width, _height, channels, pixels} = Png.decode!(path)

    for py <- (y + 2)..(y + h - 3),
        px <- (x + 4)..(x + div(w, 2)),
        reduce: 0 do
      best ->
        offset = (py * width + px) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        max(best, max(r, max(g, b)))
    end
  end
end
