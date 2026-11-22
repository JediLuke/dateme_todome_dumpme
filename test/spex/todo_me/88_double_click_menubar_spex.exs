defmodule TodoMe.DoubleClickMenubarSpex do
  @moduledoc """
  A double-click on a menubar icon opens its menu and leaves it open.

  From QA shift 20261014-163001 (B-156): contrib's `IconMenu` toggles its
  menu on every press, so the second press of a double-click closed the menu
  the first had just opened. The icon seemed to do nothing. Same race as
  B-154 (modals) and B-155 (dropdown options).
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

    scenario "a deliberate press on the icon later still closes it" do
      # T-97 part 1b: Settings is the band's last icon menu (View went).
      given_ "the Settings menu, double-clicked open", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        zone = AppReset.todos().time_zone
        point = double_click_icon!("icon_menu_settings")
        Process.sleep(600)
        {:ok, Map.merge(context, %{point: point, zone: zone})}
      end

      when_ "the icon is pressed once more", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(400)
        {:ok, context}
      end

      and_ "the spot where its Pacific/Honolulu row was is clicked", context do
        click_row!("icon_menu_settings_tz:Pacific/Honolulu")
        {:ok, context}
      end

      then_ "the time zone did not change: the menu had closed", context do
        Process.sleep(300)

        assert AppReset.todos().time_zone == context.zone,
               "the icon's press did not close the menu: its Honolulu row took the click " <>
                 "(time zone now #{inspect(AppReset.todos().time_zone)})"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # Presses the icon twice, 60 ms apart (a person's double-click), and
  # returns the point pressed.
  defp double_click_icon!(icon_id) do
    {x, y} = AppReset.click_element_at!(icon_id)
    Process.sleep(60)
    Probes.click(x, y)
    {x, y}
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
        raise "menu row #{inspect(row_id)} is not registered"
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
