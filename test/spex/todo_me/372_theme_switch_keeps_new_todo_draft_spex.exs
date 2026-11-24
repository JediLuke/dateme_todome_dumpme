defmodule TodoMe.ThemeSwitchKeepsNewTodoDraftSpex do
  @moduledoc """
  A Day / Night switch changes colour only (T-177, QA F-050; shell spec §4,
  §7 item 11). The switch rebuilds every layer, and New TODO's parked draft
  lived only in the dialog, so a draft typed, parked by the press on ⋯, and
  then followed by Day was gone: + New TODO opened an empty Title and
  `new_todo_unsaved?` fell to false. The draft must come back after the
  switch, and Create must store it (D8: typed text is never lost).

  All by mouse, as Luke works: + New TODO, typing, ⋯ (parks), ⋯ (the menu),
  Day, + New TODO, Create. The checks are the view snapshot and the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @title "Carried across the switch"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "A theme switch keeps New TODO's parked draft",
    description: "a draft parked by the press on ⋯ survives Day and is created (T-177)",
    tags: [:menubar, :mouse, :theme, :create] do
    scenario "type a draft, park it with ⋯, press Day, reopen New TODO and create it" do
      given_ "night, the list, and a title typed into New TODO", context do
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
        # The reset rebuilds the layers; let it settle before the first press.
        Process.sleep(600)
        count = length(AppReset.todos().all)

        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "+ New TODO did not open"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]),
               "New TODO's buttons never drew"

        Process.sleep(300)
        Probes.send_text(@title)

        assert AppReset.wait_for_view(&(&1.new_todo_unsaved? == true)),
               "the typed title did not make the draft unsaved"

        {:ok, Map.put(context, :count, count)}
      end

      when_ "⋯ parks the draft, ⋯ opens the menu, and Day is pressed", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the press on ⋯ left New TODO open"
        Process.sleep(600)

        open_menu!()
        {x, y} = AppReset.element_point!({:main_menu_theme, :day})
        Probes.click(x, y)
        assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the draft is still unsaved, comes back in New TODO, and Create stores it", context do
        assert AppReset.wait_for_view(&(&1.new_todo_unsaved? == true)),
               "the switch threw the parked draft away: new_todo_unsaved? is false"

        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "+ New TODO did not reopen"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]),
               "New TODO's buttons never drew after the switch"

        assert AppReset.wait_for_text?(@title), "the reopened New TODO does not show the draft"

        Process.sleep(700)
        AppReset.press_element!(:create_todo)

        assert AppReset.wait_for_todos(
                 &(length(&1.all) == context.count + 1 and
                     Enum.any?(&1.all, fn todo -> todo.title == @title end)),
                 5_000
               ),
               "Create did not store the carried draft, or a TODO went missing"

        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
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
