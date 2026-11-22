defmodule TodoMe.DoubleClickMenubarSpex do
  @moduledoc """
  A double-click on the menubar's dots opens the one menu and leaves it open.

  From QA shift 20261014-163001 (B-156): contrib's `IconMenu` toggles its
  menu on every press, so the second press of a double-click closed the menu
  the first had just opened. The icon seemed to do nothing. Same race as
  B-154 (modals) and B-155 (dropdown options). Since T-97 part 2 the one
  menu behind the three dots is the menubar's only menu.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-clicked menubar icon is one click",
    description: "the second press does not close the menu the first opened",
    tags: [:menubar, :mouse] do
    scenario "the one menu stays open and its rows work" do
      given_ "the bare list", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the three dots are double-clicked", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      and_ "its Keyboard shortcuts row is clicked", context do
        {x, y} = AppReset.element_point!({:main_menu_row, :help})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the shortcuts open", context do
        assert AppReset.wait_for_view(&(&1.dialog == :help)),
               "the menu was not open to take the row's click: " <>
                 inspect(Map.take(AppReset.view(), [:dialog, :focus, :selected_uuid]))

        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a deliberate press on the dots later still closes it" do
      # T-97 part 2: the Settings icon, the band's last icon menu, went; the
      # one menu's dots are the only menubar control left.
      given_ "the one menu, double-clicked open", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        assert AppReset.wait_for_text?("Keyboard shortcuts"), "the double-click opened no menu"
        Process.sleep(600)
        row = AppReset.element_point!({:main_menu_row, :help})
        {:ok, Map.merge(context, %{point: {x, y}, row: row})}
      end

      when_ "the dots are pressed once more", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(400)
        {:ok, context}
      end

      and_ "the spot where its Keyboard shortcuts row was is clicked", context do
        {x, y} = context.row
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the shortcuts did not open: the menu had closed", context do
        assert AppReset.view().dialog != :help,
               "the dots' press did not close the menu: its Keyboard shortcuts row took the click"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
