defmodule TodoMe.PickBoxMissThenSearchSpex do
  @moduledoc """
  A press on a pane picker's candidate box that misses every row hands the
  keyboard back to its field 120 ms later (B-194), and so does a press on
  the editor's empty space (B-125), unless something else has taken the
  keyboard since: a press on the search bar inside that window keeps it,
  and what you type then searches.

  From QA B-426 (shift 20261018-211001; STATE's P2-05 lead): the
  "make subtask of…" and "+ blocked by…" boxes' hand-back checked only that
  the query was not blank, and the editor's checked only which field blurred
  (B-269 fixed the same race for the refused-press hand-back). A
  search bar pressed within the window lost the keyboard to the picker, and
  the search text went into the query instead (Enter there would have moved
  or linked the open TODO). On a busy machine the window is the pane's lag,
  not 120 ms. Typed with real key presses; the box and the bar are pressed
  by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @open "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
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

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # Opens `@open`, types cobalt into `field`, and returns the pane offset,
  # the search bar's screen point and the TODO's stored links.
  defp open_with_candidates!(field, focus, first_row) do
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@open)
    Process.sleep(300)
    AppReset.click_todo!(@open)
    uuid = AppReset.todo!(@open).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
    assert AppReset.wait_for_on_screen?([field])
    search = screen_centre!(:search_field)
    Process.sleep(300)
    {cx, cy} = AppReset.click_element_at!(field)
    {left, top, width, height} = bounds(field)
    offset = {cx - (left + width / 2), cy - (top + height / 2)}

    assert AppReset.wait_for_view(&(&1.focus == focus)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    Process.sleep(200)
    Keyboard.type("cobalt")
    assert AppReset.wait_for_on_screen?([first_row]), "typing cobalt listed no TODOs"

    # A candidate row's id stays registered once any box drew it; the title
    # drawn by the box as well as by the list row is this box's (QA B-447).
    assert AppReset.wait_for_text_count?("Plan the cobalt expedition", 2),
           "typing cobalt drew no candidate in the box"

    Process.sleep(300)
    %{offset: offset, search: search, links: AppReset.todo!(@open).links}
  end

  # The box's heading strip, above its first row: a press that picks nothing.
  defp miss_box_then_search(box, context) do
    {dx, dy} = context.offset
    {x, y, _w, _h} = bounds(box)
    {sx, sy} = context.search
    Probes.click(round(x + 10 + dx), round(y + 6 + dy))
    Process.sleep(40)
    Probes.click(sx, sy)
    Process.sleep(600)
    Keyboard.type("water")
  end

  defp assert_search_kept(context) do
    assert AppReset.wait_for_todos(&(&1.search == "water")),
           "the search reads #{inspect(AppReset.todos().search)} and focus is " <>
             "#{inspect(AppReset.view().focus)}: the picker took the keyboard back"

    assert AppReset.view().focus == :search
    assert AppReset.todo!(@open).links == context.links
  end

  spex "A missed press hands back nothing once the search bar has the keys",
    description: "make subtask of…, + blocked by… and the editor: a miss, then the search bar",
    tags: [:details, :subtasks, :blockers, :search, :focus] do
    scenario "make subtask of…'s box missed, then the search bar pressed" do
      given_ "\"Old idea\" open with cobalt typed into make subtask of…", context do
        {:ok,
         Map.merge(
           context,
           open_with_candidates!(:parent_pick_field, :parent_pick, :parent_pick_0)
         )}
      end

      when_ "the box's heading is pressed, then the search bar 40 ms later, and water typed",
            context do
        miss_box_then_search(:parent_pick_box, context)
        {:ok, context}
      end

      then_ "the search reads water and the TODO has no parent", context do
        assert_search_kept(context)
        {:ok, context}
      end
    end

    scenario "+ blocked by…'s box missed, then the search bar pressed" do
      given_ "\"Old idea\" open with cobalt typed into + blocked by…", context do
        TodoMe.RadixCache.TodoStore.set_search("")
        assert AppReset.wait_for_todos(&(&1.search == ""))

        {:ok,
         Map.merge(
           context,
           open_with_candidates!(:blocker_pick_field, :blocker_pick, :blocker_pick_0)
         )}
      end

      when_ "the box's heading is pressed, then the search bar 40 ms later, and water typed",
            context do
        miss_box_then_search(:blocker_pick_box, context)
        {:ok, context}
      end

      then_ "the search reads water and the TODO waits on nothing", context do
        assert_search_kept(context)
        {:ok, context}
      end
    end

    scenario "the editor's empty space pressed, then the search bar" do
      given_ "\"Old idea\" in the editor with \" one\" typed into its title", context do
        TodoMe.RadixCache.TodoStore.set_search("")
        assert AppReset.wait_for_todos(&(&1.search == ""))
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@open)
        Process.sleep(300)
        AppReset.click_todo!(@open)
        uuid = AppReset.todo!(@open).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
        search = screen_centre!(:search_field)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        Process.sleep(400)
        Keyboard.type(" one")
        Process.sleep(200)
        {:ok, Map.merge(context, %{search: search, links: AppReset.todo!(@open).links})}
      end

      when_ "blank editor space is pressed, then the search bar 40 ms later, and water typed",
            context do
        # Left of the button row: nothing is drawn there (spex 77).
        {:ok, %{position: %{x: x, y: y}}} =
          ScenicMcp.Tools.hover_element(%{"element_id" => "cancel_edit"})

        {sx, sy} = context.search
        Probes.click(x - 250, y)
        Process.sleep(40)
        Probes.click(sx, sy)
        Process.sleep(600)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the search reads water and the title is not saved", context do
        assert_search_kept(context)
        assert AppReset.view().editing?, "the presses left the editor"
        assert AppReset.todo!(@open).title == @open
        {:ok, context}
      end
    end
  end
end
