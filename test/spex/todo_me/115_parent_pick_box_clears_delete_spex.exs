defmodule TodoMe.ParentPickBoxClearsDeleteSpex do
  @moduledoc """
  The details pane's "↳ make subtask of…" candidate box, opened under its
  field in a narrow window, ends above the pane's Delete button: a press on
  the box's last pixel row picks nothing and opens nothing.

  From QA B-194's leftover (shift 20261015-111002): at 1100×720, with
  History hidden, four candidates ended 2 px into Delete, and a press on
  the box's bottom edge opened "Delete this TODO?". Typed with real key
  presses; the TODO is opened and the box pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  # An element's semantic bounds, `{left, top, width, height}`: in the
  # pane's own coordinates, so a spex adds the pane's offset itself.
  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    b = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    {get.(:left), get.(:top), get.(:width), get.(:height)}
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "Make subtask of…'s candidates end above Delete",
    description: "at 1100×720 the four-row box stops short of the pane's Delete button",
    tags: [:subtasks, :details, :resize] do
    scenario "a press on the box's bottom edge opens nothing" do
      given_ "four candidates listed under the field at 1100×720", context do
        ViewportResizer.resize(1100, 720)
        Process.sleep(900)
        MemexSeeder.reset_with_bulk!(30)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Bulk row 001")
        Process.sleep(300)
        AppReset.click_todo!("Bulk row 001")
        uuid = AppReset.todo!("Bulk row 001").uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        assert AppReset.wait_for_on_screen?([:delete_todo])
        Process.sleep(300)
        {cx, cy} = AppReset.click_element_at!(:parent_pick_field)
        {left, top, width, height} = bounds(:parent_pick_field)
        offset = {cx - (left + width / 2), cy - (top + height / 2)}
        Process.sleep(300)
        Keyboard.type("bulk row")
        assert AppReset.wait_for_on_screen?([:parent_pick_3])
        {:ok, Map.merge(context, %{uuid: uuid, offset: offset})}
      end

      when_ "the box's last pixel row is pressed, above Delete", context do
        {dx, dy} = context.offset
        {x, y, w, h} = bounds(:parent_pick_box)
        {del_x, del_y, del_w, _del_h} = bounds(:delete_todo)
        px = max(x, del_x) + 10
        py = y + h - 1

        assert px < x + w and px < del_x + del_w and abs(py - del_y) <= 8,
               "the box #{inspect({x, y, w, h})} does not end by Delete at " <>
                 "#{inspect(bounds(:delete_todo))}: the layout moved; re-aim this spex"

        Probes.click(round(px + dx), round(py + dy))
        Process.sleep(700)
        {:ok, Map.merge(context, %{box: {x, y, w, h}, delete_top: del_y})}
      end

      then_ "no dialog opened, nothing moved, and the box ends above Delete", context do
        assert AppReset.view().dialog == nil,
               "a press on the candidate box's bottom edge reached Delete: " <>
                 inspect(AppReset.view().dialog)

        assert parent_uuid(stored("Bulk row 001")) == nil
        assert AppReset.view().selected_uuid == context.uuid
        {_x, y, _w, h} = context.box

        assert y + h < context.delete_top,
               "the candidate box ends at #{y + h}, over Delete's top at #{context.delete_top}"

        {:ok, context}
      end
    end
  end
end
