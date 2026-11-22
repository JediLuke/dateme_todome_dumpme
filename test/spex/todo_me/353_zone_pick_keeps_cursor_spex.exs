defmodule TodoMe.ZonePickKeepsCursorSpex do
  @moduledoc """
  A time-zone pick changes how times are drawn and nothing else (QA F-041,
  T-145): the list's cursor stays where it was. From no cursor, a pick used
  to put the highlight on the first row, so the next space marked
  "Cancelled thing" done though nobody had chosen it.

  The checks are the store: the cursor and the bystander's status.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @settings_file "/tmp/todome_test_settings.json"
  @bystander "Cancelled thing"
  @chosen "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(1_200)

    on_exit(fn ->
      TodoStore.set_time_zone(:system)
      File.rm(@settings_file)
    end)

    :ok
  end

  spex "A zone pick keeps the cursor",
    description: "a time-zone pick moves no cursor, so a following space acts on nobody's TODO",
    tags: [:menubar, :mouse, :time_zone, :cursor] do
    scenario "with nothing highlighted, a pick highlights nothing and space changes nothing" do
      given_ "the list on the system clock with no cursor", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        TodoStore.set_cursor(nil)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.time_zone == :system and todos.cursor == nil
               end)

        assert status(@bystander) == "cancelled"
        {:ok, context}
      end

      when_ "UTC is picked from the one menu's zone list", context do
        pick_zone!("UTC")
        {:ok, context}
      end

      then_ "no row is highlighted", context do
        Process.sleep(500)
        assert AppReset.todos().cursor == nil, "the zone pick put the cursor on a row"
        {:ok, context}
      end

      when_ "space is pressed", context do
        Keyboard.chord(:key_space)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "#{@bystander} is still cancelled", context do
        assert status(@bystander) == "cancelled",
               "space after a zone pick changed #{@bystander}, which nobody chose"

        {:ok, context}
      end
    end

    scenario "with a row highlighted, a pick leaves the highlight on it" do
      given_ "the list on the system clock, the cursor on #{@chosen}", context do
        AppReset.reset_view!()
        TodoStore.set_time_zone(:system)
        uuid = Enum.find(AppReset.todos().all, &(&1.title == @chosen)).uuid
        TodoStore.set_cursor(uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.time_zone == :system and todos.cursor == uuid
               end)

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Asia/Tokyo is picked from the one menu's zone list", context do
        pick_zone!("Asia/Tokyo")
        {:ok, context}
      end

      then_ "the cursor is still on #{@chosen}", context do
        Process.sleep(500)
        assert AppReset.todos().cursor == context.uuid, "the zone pick moved the cursor"
        {:ok, context}
      end
    end
  end

  defp pick_zone!(zone) do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)
    {x, y} = AppReset.element_point!({:main_menu_row, :time_zone})
    Probes.click(x, y)
    assert AppReset.wait_for_text?(zone), "Time zone opened no zone list"
    Process.sleep(200)
    {x, y} = AppReset.element_point!({:main_menu_zone, zone})
    Probes.click(x, y)

    assert AppReset.wait_for_todos(fn todos -> todos.time_zone == zone end),
           "the press on #{zone} did not apply it"

    assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the pick left the menu open"
  end

  defp status(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).status
end
