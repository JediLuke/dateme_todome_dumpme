defmodule TodoMe.MenubarSpex do
  @moduledoc """
  The menubar beside New TODO: three icons, each a dropdown of rows.

  From the 2026-09-28 request: "next to the 'new todo' it would be nice to
  get a menubar, then we can hide stuff like these settings behind one of
  those dropdown menubars" — with the time zone as the first setting,
  because the calendar had been highlighting the UTC day.

  Rows are clicked by their registered bounds rather than by
  `click_element`: the widget registers each row as
  `icon_menu_<menu>_<row id>`, a string, and the element table resolves
  names as atoms.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @settings_file "/tmp/todome_test_settings.json"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    File.rm(@settings_file)
    :ok
  end

  spex "Menubar",
    description: "commands, views and the time zone, from dropdowns",
    tags: [:journey, :menubar] do
    # T-95 part 1b-2: the view is chosen in one place, the band's switch
    # (shell spec §5: the View menu's toggles are merged into it). The View
    # menu keeps "Keyboard shortcuts" until the one menu (T-97) takes it.
    scenario "the View menu holds Keyboard shortcuts and no view rows" do
      when_ "the View menu is opened over the list", context do
        AppReset.reset_view!()
        open_menu!("icon_menu_view")
        {:ok, context}
      end

      then_ "its only row is Keyboard shortcuts", context do
        assert wait_for_row?("icon_menu_view_menu_help"),
               "the View menu has no Keyboard shortcuts row"

        rows =
          for id <- ~w(list kanban calendar),
              row_bounds("icon_menu_view_menu_view_" <> id),
              do: id

        assert rows == [], "the View menu still offers views: #{inspect(rows)}"
        {:ok, context}
      end

      when_ "Keyboard shortcuts is pressed", context do
        click_row!("icon_menu_view_menu_help")
        {:ok, context}
      end

      then_ "the shortcuts open, and no TODO was opened under the row", context do
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end),
               "the View menu's Keyboard shortcuts row did not open the shortcuts"

        assert AppReset.view().selected_uuid == nil,
               "the menu row's click fell through to the card underneath it"

        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "the band's switch is where the view is chosen" do
      when_ "Board is pressed on the band's switch", context do
        AppReset.reset_view!()
        AppReset.press_element!(:view_seg_kanban)
        {:ok, context}
      end

      then_ "the board is showing" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_text_matching?(~r/^Untriaged  \d+$/), "no board column header"
        :ok
      end

      when_ "List is pressed the same way", context do
        AppReset.press_element!(:view_seg_list)
        {:ok, context}
      end

      then_ "the list is back" do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end

    # B-012 / INBOX U-003: "pressing escape should get us out of any
    # dropdowns if they're active". The menu used to close and the root's
    # Back ran on the same press, closing the details pane underneath.
    scenario "Esc closes an open menu, and only the menu" do
      when_ "a TODO is open, the one menu is opened, and Esc is pressed", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Water the plants")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)

        press_dots!()
        assert AppReset.wait_for_text?("Mark done"), "the one menu did not open"
        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, Map.put(context, :todo, todo)}
      end

      then_ "the menu is closed and the details pane is still open", context do
        assert AppReset.wait_for_no_text?("Mark done"), "Esc did not close the menu"

        assert AppReset.view().selected_uuid == context.todo.uuid,
               "Esc closed the details pane underneath the menu as well"

        {:ok, context}
      end

      then_ "the next Esc is the usual Back", context do
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end),
               "with no menu open, Esc no longer closed the details pane"

        {:ok, context}
      end
    end

    scenario "the one menu runs commands" do
      when_ "Keyboard shortcuts is chosen from the one menu", context do
        AppReset.reset_view!()
        press_dots!()
        {x, y} = AppReset.element_point!({:main_menu_row, :help})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the shortcuts open" do
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end)
        Probes.send_keys("escape", [])
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        :ok
      end
    end

    scenario "the Settings menu changes the time zone" do
      when_ "Honolulu is chosen", context do
        AppReset.reset_view!()
        open_menu!("icon_menu_settings")
        click_row!("icon_menu_settings_tz:Pacific/Honolulu")
        {:ok, context}
      end

      then_ "today is reckoned in Honolulu" do
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == "Pacific/Honolulu" end)
        assert AppReset.todos().today == DateTime.to_date(DateTime.now!("Pacific/Honolulu"))
        :ok
      end

      when_ "Auckland is chosen", context do
        open_menu!("icon_menu_settings")
        click_row!("icon_menu_settings_tz:Pacific/Auckland")
        {:ok, context}
      end

      then_ "today is reckoned in Auckland, and the calendar opens on it" do
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == "Pacific/Auckland" end)
        auckland = DateTime.to_date(DateTime.now!("Pacific/Auckland"))
        assert AppReset.todos().today == auckland

        TodoMe.RadixCache.ViewStore.show_calendar()
        assert AppReset.wait_for_view(fn view -> view.mode == :calendar end)
        assert AppReset.wait_for_text?(Calendar.strftime(auckland, "%A, %B %-d"))
        :ok
      end

      when_ "the system clock is chosen again", context do
        TodoMe.RadixCache.ViewStore.show_list()
        open_menu!("icon_menu_settings")
        click_row!("icon_menu_settings_tz:system")
        {:ok, context}
      end

      then_ "today is the machine's" do
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == :system end)
        {{year, month, day}, _time} = :calendar.local_time()
        assert AppReset.todos().today == Date.new!(year, month, day)
        :ok
      end
    end

    scenario "a picked zone saves itself (T-96, Q-111 B a)" do
      when_ "UTC is chosen from the Settings menu, and nothing else", context do
        AppReset.reset_view!()
        File.rm(@settings_file)
        open_menu!("icon_menu_settings")
        click_row!("icon_menu_settings_tz:UTC")
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == "UTC" end)
        {:ok, context}
      end

      then_ "the settings file already holds the zone, so a restart keeps it" do
        assert wait_for_file(~s("time_zone": "UTC")),
               "picking UTC did not save it: #{inspect(File.read(@settings_file))}"

        :ok
      end

      then_ "the menu offers no Save Settings as Default" do
        open_menu!("icon_menu_settings")
        assert row_bounds("icon_menu_settings_tz:UTC"), "the Settings menu did not open"
        refute row_bounds("icon_menu_settings_menu_save_settings"), "Save Settings is still a row"
        refute AppReset.wait_for_text?("Save Settings as Default", 500)
        # The band's bare right end shuts the menu (no title bar since T-95 part 2).
        Probes.click(1580, 26)
        Process.sleep(300)
        File.rm(@settings_file)
        AppReset.reset_view!()
        :ok
      end
    end

    scenario "a zone that can't be saved is still applied, and the status bar says why" do
      when_ "the settings file can't be written and Europe/Berlin is chosen", context do
        AppReset.reset_view!()
        original = Application.get_env(:todo_me, :settings_path)
        # A path under a file: `mkdir_p` fails with :enotdir.
        File.write!("/tmp/todome_test_settings_blocker", "")
        Application.put_env(:todo_me, :settings_path, "/tmp/todome_test_settings_blocker/s.json")
        open_menu!("icon_menu_settings")
        click_row!("icon_menu_settings_tz:Europe/Berlin")
        {:ok, Map.put(context, :original, original)}
      end

      then_ "the zone is Berlin and the error names the failed save", context do
        assert AppReset.wait_for_todos(fn todos -> todos.time_zone == "Europe/Berlin" end),
               "the zone was not applied when its save failed"

        assert AppReset.wait_for_todos(fn todos ->
                 is_binary(todos.last_error) and todos.last_error =~ "Could not save settings"
               end),
               "no error for the failed save: #{inspect(AppReset.todos().last_error)}"

        Application.put_env(:todo_me, :settings_path, context.original)
        File.rm("/tmp/todome_test_settings_blocker")
        AppReset.reset_view!()
        File.rm(@settings_file)
        {:ok, context}
      end
    end
  end

  defp wait_for_file(text, tries \\ 20) do
    cond do
      match?({:ok, _}, File.read(@settings_file)) and File.read!(@settings_file) =~ text -> true
      tries > 0 -> Process.sleep(150) && wait_for_file(text, tries - 1)
      true -> false
    end
  end

  # ── driving the widget ────────────────────────────────────────────────────

  # The one menu opens from the three dots (T-97).
  defp press_dots! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    Process.sleep(400)
  end

  defp open_menu!(icon_id) do
    Probes.click_element(icon_id)
    Process.sleep(400)
  end

  defp wait_for_row?(row_id, tries \\ 10) do
    cond do
      row_bounds(row_id) != nil -> true
      tries > 0 -> Process.sleep(150) && wait_for_row?(row_id, tries - 1)
      true -> false
    end
  end

  # Rows register under string ids with screen bounds; click the centre.
  defp click_row!(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{left: x, top: y, width: w, height: h} ->
        Probes.click(x + w / 2, y + h / 2)
        Process.sleep(500)

      nil when tries > 0 ->
        Process.sleep(150)
        click_row!(row_id, tries - 1)

      nil ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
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
