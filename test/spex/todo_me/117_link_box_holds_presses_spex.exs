defmodule TodoMe.LinkBoxHoldsPressesSpex do
  @moduledoc """
  The details editor's `[[` link box stops every press inside it. In a
  short window it opens over Cancel and Save; a press on its edge, its
  heading or a gap between two rows picks nothing and presses nothing
  under it, and the description keeps the keyboard.

  From QA B-209 (shift 20261015-114001): at 800×500 three candidates reach
  down over Cancel, and a press on the box's foot pressed Cancel:
  the editor closed and the draft was thrown away. Typed with real key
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

  spex "The [[ link box holds its presses",
    description: "a press on the box's edge over Cancel keeps the editor and its draft",
    tags: [:links, :edit, :resize] do
    scenario "a press on the box's bottom edge, over Cancel, cancels nothing" do
      given_ "three candidates listed over Cancel and Save at 800×500", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        MemexSeeder.reset_with_bulk!(30)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Bulk row 001")
        Process.sleep(300)
        AppReset.click_todo!("Bulk row 001")
        todo = AppReset.todo!("Bulk row 001")
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        {cx, cy} = AppReset.click_element_at!(:description_editor)
        {left, top, width, height} = bounds(:description_editor)
        offset = {cx - (left + width / 2), cy - (top + height / 2)}
        Process.sleep(300)
        Keyboard.chord(:key_end)
        Process.sleep(200)
        Keyboard.type(" [[bulk")
        assert AppReset.wait_for_on_screen?([:link_pick_2]), "[[bulk listed fewer than 3 rows"
        Process.sleep(300)
        {:ok, Map.merge(context, %{todo: todo, offset: offset})}
      end

      when_ "the box's foot, under its last row, is pressed over Cancel", context do
        {dx, dy} = context.offset

        last =
          [:link_pick_4, :link_pick_3, :link_pick_2]
          |> Enum.find(&AppReset.wait_for_on_screen?([&1], 100))

        {x, y, w, h} = bounds(last)
        {cancel_x, cancel_y, cancel_w, cancel_h} = bounds(:cancel_edit)
        px = cancel_x + cancel_w / 2
        py = y + h + 2

        assert px > x and px < x + w and py > cancel_y and py < cancel_y + cancel_h,
               "the box's last row #{inspect({x, y, w, h})} does not end over Cancel at " <>
                 "#{inspect(bounds(:cancel_edit))}: the layout moved; re-aim this spex"

        Probes.click(round(px + dx), round(py + dy))
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the editor is still open, and the next keys reach the description", context do
        assert AppReset.view().editing?,
               "a press on the link box's foot reached Cancel: the editor closed"

        Keyboard.type(" kept")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 stored = Enum.find(todos.all, &(&1.uuid == context.todo.uuid))
                 is_binary(stored.data) and String.ends_with?(stored.data, "[[bulk kept")
               end),
               "the description after Ctrl+S reads #{inspect(AppReset.todo!("Bulk row 001").data)}"

        {:ok, context}
      end
    end
  end
end
