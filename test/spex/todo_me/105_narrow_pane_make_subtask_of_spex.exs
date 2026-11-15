defmodule TodoMe.NarrowPaneMakeSubtaskOfSpex do
  @moduledoc """
  The details pane's "↳ make subtask of…" field in a narrower window: it is
  drawn right of the subtask rows, its candidates open under it, and a
  pressed candidate moves the open TODO under that TODO.

  From QA B-191 (shift 20261015-050001): the field needed 390 + 160 px of
  the section's width, so at 1100×720 (a 530-px pane) it was parked and the
  pane had no route to give a TODO a parent. Typed with real key presses;
  the TODO is opened and the candidate picked by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"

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

  spex "Make subtask of… in a narrow details pane",
    description: "the pane offers the field at 1100×720, and a picked row moves the TODO",
    tags: [:subtasks, :details, :resize] do
    scenario "at 1100×720 the field is drawn and a pressed candidate becomes the parent" do
      given_ "a top-level TODO is open in the pane of a 1100×720 window", context do
        ViewportResizer.resize(1100, 720)
        Process.sleep(900)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@moved)} did not open it in the pane"

        assert AppReset.wait_for_on_screen?([:subtask_field])
        assert parent_uuid(stored(@moved)) == nil
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      then_ "make subtask of… is on screen", context do
        assert AppReset.wait_for_on_screen?([:parent_pick_field]),
               "the pane's make subtask of… field is parked off screen at 1100×720"

        {:ok, context}
      end

      when_ "a query is typed into it and its first candidate pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("cobalt exp")

        assert AppReset.wait_for_text?("Make subtask of — click"),
               "typing into make subtask of… listed no TODOs"

        Process.sleep(200)
        AppReset.click_element_at!(:parent_pick_0)
        {:ok, context}
      end

      then_ "storage holds the link and the candidates are gone", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@moved)) == context.parent.uuid
               end),
               "#{inspect(@moved)} was not moved under #{inspect(@parent)}: " <>
                 inspect(stored(@moved).links)

        assert AppReset.wait_for_no_text?("Make subtask of — click")
        assert AppReset.view().selected_uuid == AppReset.todo!(@moved).uuid
        {:ok, context}
      end
    end

    scenario "a press between two candidates over New subtask… picks nothing and opens nothing" do
      given_ "four candidates listed over New subtask… at 1100×720", context do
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
        assert AppReset.wait_for_on_screen?([:new_subtask])
        Process.sleep(300)
        {cx, cy} = AppReset.click_element_at!(:parent_pick_field)
        {left, top, width, height} = bounds(:parent_pick_field)
        offset = {cx - (left + width / 2), cy - (top + height / 2)}
        Process.sleep(300)
        Keyboard.type("bulk row")
        assert AppReset.wait_for_on_screen?([:parent_pick_3])
        {:ok, Map.merge(context, %{uuid: uuid, offset: offset})}
      end

      when_ "the gap between the third and fourth rows is pressed, over the button", context do
        {dx, dy} = context.offset
        {x, y, _w, _h} = bounds(:parent_pick_3)
        {bx, by, bw, bh} = bounds(:new_subtask)
        {px, py} = {x + 30, y - 1}

        assert px > bx and px < bx + bw and py > by and py < by + bh,
               "the gap #{inspect({px, py})} is not over New subtask… at " <>
                 "#{inspect({bx, by, bw, bh})}: the layout moved; re-aim this spex"

        point = {round(px + dx), round(py + dy)}
        Probes.click(elem(point, 0), elem(point, 1))
        Process.sleep(700)
        {:ok, context}
      end

      then_ "no dialog opened, nothing moved, and typing goes on in the field", context do
        assert AppReset.view().dialog == nil,
               "the press fell through the candidates onto New subtask…: " <>
                 inspect(AppReset.view().dialog)

        assert parent_uuid(stored("Bulk row 001")) == nil
        assert AppReset.view().selected_uuid == context.uuid
        Keyboard.type(" 005")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        target = AppReset.todo!("Bulk row 005").uuid

        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored("Bulk row 001")) == target
               end),
               "after the press the field no longer had the keyboard: " <>
                 "\" 005\" + Enter did not pick Bulk row 005"

        {:ok, context}
      end
    end
  end
end
