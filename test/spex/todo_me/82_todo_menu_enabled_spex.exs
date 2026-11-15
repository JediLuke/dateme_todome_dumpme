defmodule TodoMe.TodoMenuEnabledSpex do
  @moduledoc """
  QA B-042 (shift 20261014-103001): with no TODO under the cursor (a search
  that matches nothing), the TODO menu's Open, Edit, Complete and Delete
  rows looked exactly as live as New TODO, and a click on one closed the
  menu and did nothing at all.

  Greyed is a pixel fact, so it is read from a screenshot: the row label's
  brightest pixel, against New TODO's in the same menu. The search is typed
  with real keys; the rows are clicked by their registered bounds.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, Png}

  @shot "/tmp/todome_spex_82_menu.png"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The TODO menu with nothing under the cursor",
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

      then_ "Open, Edit, Complete and Delete are grey; New TODO is not", context do
        TodoMe.TestHelpers.Screenshot.take!(@shot, 400)
        new_todo = brightest(@shot, row_bounds!("icon_menu_todo_menu_new_todo"))

        for row <- ~w(open_details edit_todo toggle_complete delete_todo) do
          bright = brightest(@shot, row_bounds!("icon_menu_todo_menu_" <> row))

          assert bright <= 130 and new_todo >= 160,
                 "#{row} is drawn as bright as a live row (#{bright}; New TODO #{new_todo})"
        end

        {:ok, context}
      end

      and_ "a click on Open TODO opens nothing", context do
        click_row!("icon_menu_todo_menu_open_details")
        Process.sleep(300)
        view = AppReset.view()
        assert view.selected_uuid == nil and view.dialog == nil, "Open TODO did something"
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

      when_ "Open TODO is chosen from the TODO menu", context do
        open_todo_menu!()
        TodoMe.TestHelpers.Screenshot.take!(@shot, 400)
        bright = brightest(@shot, row_bounds!("icon_menu_todo_menu_open_details"))
        assert bright >= 160, "Open TODO is still grey (#{bright}) with a cursor"
        click_row!("icon_menu_todo_menu_open_details")
        {:ok, context}
      end

      then_ "the TODO under the cursor opens", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.cursor end),
               "Open TODO didn't open the cursor's TODO"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  defp open_todo_menu! do
    Probes.click_element("icon_menu_todo")
    Process.sleep(400)
    row_bounds!("icon_menu_todo_menu_open_details")
  end

  defp click_row!(row_id) do
    %{left: x, top: y, width: w, height: h} = row_bounds!(row_id)
    Probes.click(x + w / 2, y + h / 2)
    Process.sleep(300)
  end

  defp row_bounds!(row_id, tries \\ 10) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    found =
      Enum.find_value(elements, fn element ->
        id = Map.get(element, "raw_id") || Map.get(element, :raw_id)
        if to_string(id) == row_id, do: Map.get(element, "bounds") || Map.get(element, :bounds)
      end)

    cond do
      found ->
        Map.new(~w(left top width height)a, fn key ->
          {key, round(Map.get(found, to_string(key)) || Map.get(found, key))}
        end)

      tries > 0 ->
        Process.sleep(150)
        row_bounds!(row_id, tries - 1)

      true ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
    end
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
