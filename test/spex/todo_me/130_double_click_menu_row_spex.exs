defmodule TodoMe.DoubleClickMenuRowSpex do
  @moduledoc """
  A double-click on a menubar row runs the row once, and its second press
  does not land on whatever the closed menu had covered.

  From QA B-224 (shift 20261015-154001): TODO menu → "Complete / reopen",
  double-clicked with the highlight on a done TODO, reopened it and then
  opened "Fix the leaking tap", the list row under the menu row, in the
  details pane. B-155 held the pointer after a toolbar list's pick; the
  menubar's rows had no such hold. Real presses 60 ms apart; asserted
  against the stores.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @done "Shipped it"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-clicked menu row is one click",
    description: "the second press goes nowhere; a later press elsewhere still works",
    tags: [:menubar, :mouse] do
    scenario "Complete / reopen double-clicked reopens once and opens nothing" do
      given_ "the bare list with the highlight on a done TODO", context do
        uuid = highlight!(@done)
        assert AppReset.todo!(@done).status == "done"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "TODO → Complete / reopen is double-clicked", context do
        open_todo_menu!()
        {x, y} = row_centre!("icon_menu_todo_menu_toggle_complete")
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the TODO is reopened and no TODO was opened behind the menu", context do
        view = AppReset.view()

        assert view.selected_uuid == nil and view.dialog == nil,
               "the second press opened something behind the closed menu: " <>
                 inspect(Map.take(view, [:selected_uuid, :dialog, :focus]))

        assert AppReset.wait_for_todos(&(&1.cursor == context.uuid)),
               "the highlight left the reopened TODO"

        refute AppReset.todo!(@done).status == "done",
               "the row did not reopen the TODO (or reopened and re-completed it)"

        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a press elsewhere just after a pick is not held" do
      given_ "the bare list with the highlight on a done TODO", context do
        highlight!(@done)
        {:ok, context}
      end

      when_ "a row is picked and a list row away from the menu clicked at once", context do
        open_todo_menu!()
        {x, y} = row_centre!("icon_menu_todo_menu_toggle_complete")
        Probes.click(x, y)
        Process.sleep(100)
        {:ok, Map.put(context, :target, AppReset.click_todo!("Write TodoMe spex"))}
      end

      then_ "that row opens", context do
        uuid = AppReset.todo!("Write TodoMe spex").uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "a press away from the closed menu was swallowed: " <>
                 inspect(Map.take(AppReset.view(), [:selected_uuid, :dialog, :focus]))

        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # Store setup, not the gesture under test: puts the list highlight on
  # `title` without opening it.
  defp highlight!(title) do
    AppReset.reset!()
    AppReset.reset_view!()
    uuid = AppReset.todo!(title).uuid
    TodoStore.set_cursor(uuid)
    assert AppReset.wait_for_todos(&(&1.cursor == uuid))
    Process.sleep(300)
    uuid
  end

  # Opens the TODO menu and waits out the icon's own double-click hold.
  defp open_todo_menu! do
    AppReset.click_element_at!("icon_menu_todo")
    Process.sleep(600)
  end

  defp row_centre!(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{left: x, top: y, width: w, height: h} ->
        {x + w / 2, y + h / 2}

      nil when tries > 0 ->
        Process.sleep(150)
        row_centre!(row_id, tries - 1)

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
