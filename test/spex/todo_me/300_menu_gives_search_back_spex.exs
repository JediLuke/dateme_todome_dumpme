defmodule TodoMe.MenuGivesSearchBackSpex do
  @moduledoc """
  A menubar menu opened by mouse while the search box has the keyboard, and
  shut with Esc, hands the keyboard back to the search box: the next letter
  is typed into the search, not taken by the list as a shortcut.

  From QA B-415 (shift 20261018-163001): the press on the menu's icon blurred
  the search box and the keyboard went to the list. After Esc an `e` opened
  the editor on the cursor TODO, and a letter that is no shortcut vanished.
  The toolbar's Filter and Sort lists did the same, shut with Esc or with a
  press outside them. Typed with real key presses; pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A menu shut with Esc gives the search box its keyboard back",
    description: "search typed, TODO menu opened by mouse, Esc, then more typing",
    tags: [:menubar, :search, :keyboard] do
    scenario "wat, the TODO menu, Esc, then e" do
      given_ "wat typed into the search box after a press on it", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("wat")
        assert AppReset.wait_for_todos(&(&1.search == "wat")), "the search box took no typing"
        {:ok, context}
      end

      when_ "the TODO menu is opened by mouse and shut with Esc, and e is typed", context do
        Probes.click_element("icon_menu_todo")
        assert AppReset.wait_for_text?("Complete / reopen"), "the TODO menu did not open"
        Process.sleep(200)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Complete / reopen"), "Esc left the menu open"
        Process.sleep(200)
        Keyboard.type("e")
        {:ok, context}
      end

      then_ "the search is wate and nothing is being edited", context do
        assert AppReset.wait_for_todos(&(&1.search == "wate"), 1_500),
               "the e did not reach the search box: search " <>
                 "#{inspect(AppReset.todos().search)}"

        Process.sleep(300)
        refute AppReset.wait_for_view(& &1.editing?, 300), "the e opened the editor"
        AppReset.reset!()
        {:ok, context}
      end
    end

    # A toolbar list has its own open and close (shift 20261018-170001).
    scenario "wat, the Filter list, Esc, then e" do
      given_ "wat typed into the search box after a press on it", context do
        type_into_search!("wat")
        {:ok, context}
      end

      when_ "the Filter list is opened by mouse and shut with Esc, and e is typed", context do
        AppReset.open_option_point!(:filter_select, 0)
        assert AppReset.wait_for_text?("Needs triage"), "the Filter list did not open"
        Process.sleep(200)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Needs triage"), "Esc left the Filter list open"
        Process.sleep(200)
        Keyboard.type("e")
        {:ok, context}
      end

      then_ "the search is wate and nothing is being edited", context do
        assert_typed_on!("wate")
        {:ok, context}
      end
    end

    # A press on the open list's own box does not shut it (QA B-417).
    scenario "wat, the Sort list shut by a press outside it, then e" do
      given_ "wat typed into the search box after a press on it", context do
        type_into_search!("wat")
        {:ok, context}
      end

      when_ "the Sort list is opened, shut by a press on the empty list, and e is typed",
            context do
        AppReset.open_option_point!(:sort_select, 0)
        assert AppReset.wait_for_text?("Priority (low first)"), "the Sort list did not open"
        Process.sleep(200)
        Probes.click(1000, 600)
        assert AppReset.wait_for_no_text?("Priority (low first)"), "the press left the list open"
        Process.sleep(200)
        Keyboard.type("e")
        {:ok, context}
      end

      then_ "the search is wate and nothing is being edited", context do
        assert_typed_on!("wate")
        {:ok, context}
      end
    end
  end

  defp type_into_search!(text) do
    AppReset.reset!()
    AppReset.reset_view!()
    AppReset.focus_field!(:search_field)
    Process.sleep(200)
    Keyboard.type(text)
    assert AppReset.wait_for_todos(&(&1.search == text)), "the search box took no typing"
  end

  defp assert_typed_on!(search) do
    assert AppReset.wait_for_todos(&(&1.search == search), 1_500),
           "the e did not reach the search box: search " <>
             "#{inspect(AppReset.todos().search)}, view " <>
             "#{inspect(Map.take(AppReset.view(), [:focus, :dialog, :editing?]))}"

    Process.sleep(300)
    refute AppReset.wait_for_view(& &1.editing?, 300), "the e opened the editor"
    AppReset.reset!()
  end
end
