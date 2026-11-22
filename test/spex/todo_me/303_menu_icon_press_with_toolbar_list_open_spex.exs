defmodule TodoMe.MenuIconPressWithToolbarListOpenSpex do
  @moduledoc """
  A press on a menubar icon while a toolbar list is open shuts the list and
  opens that icon's menu, in one press, as a press on the other toolbar box
  switches lists in one press.

  From the B-419 lead (QA B-420, shift 20261018-183001): while a list is
  open the bar captures the pointer, and Scenic gives a captured press to the
  capturer only, so the menubar never heard it. The list shut, and the TODO
  menu took a second press. The reverse, a press on a toolbar box with a
  menubar menu open, already switched in one press: guarded here too.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.AppReset

  @todo_menu_row "Mark done"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A press on a menubar icon with a toolbar list open opens its menu",
    description: "Sort or Filter open, the TODO icon pressed once",
    tags: [:toolbar, :menubar, :mouse] do
    scenario "the Sort list open" do
      given_ "the Sort list is open", context do
        open_list!(:sort_select, "Priority (low first)")
        {:ok, context}
      end

      when_ "the TODO menu's icon is pressed once", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the Sort list is shut and the TODO menu is open", context do
        assert_switched_to_menu!("Priority (low first)", "Sort")
        {:ok, context}
      end
    end

    scenario "the Filter list open" do
      given_ "the Filter list is open", context do
        open_list!(:filter_select, "Needs triage")
        {:ok, context}
      end

      when_ "the TODO menu's icon is pressed once", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the Filter list is shut and the TODO menu is open", context do
        assert_switched_to_menu!("Needs triage", "Filter")
        {:ok, context}
      end
    end

    scenario "the TODO menu open, the Sort box pressed" do
      given_ "the TODO menu is open", context do
        AppReset.reset!()
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        assert AppReset.wait_for_text?(@todo_menu_row), "the TODO menu did not open"
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the Sort box is pressed once", context do
        AppReset.click_element_at!(:sort_select)
        {:ok, context}
      end

      then_ "the menu is shut and the Sort list is open", context do
        assert AppReset.wait_for_text?("Priority (low first)", 1_500),
               "one press on the Sort box with the TODO menu open did not open its list"

        assert AppReset.wait_for_no_text?(@todo_menu_row, 1_500), "the TODO menu stayed open"
        Probes.send_keys("escape", [])
        assert AppReset.wait_for_no_text?("Priority (low first)"), "Esc left the Sort list open"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  defp open_list!(id, option) do
    AppReset.reset!()
    AppReset.click_element_at!(id)
    assert AppReset.wait_for_text?(option), "the press on #{id} did not open its list"
    assert not AppReset.wait_for_text?(@todo_menu_row, 200), "the TODO menu is already open"
    Process.sleep(300)
  end

  defp assert_switched_to_menu!(option, name) do
    assert AppReset.wait_for_no_text?(option, 1_500),
           "a press on the TODO icon left the #{name} list open"

    assert AppReset.wait_for_text?(@todo_menu_row, 1_500),
           "one press on the TODO icon with the #{name} list open did not open the TODO menu"

    Probes.send_keys("escape", [])
    assert AppReset.wait_for_no_text?(@todo_menu_row), "Esc left the TODO menu open"
    AppReset.reset!()
  end
end
