defmodule TodoMe.HiddenCursorKeepsScrollSpex do
  @moduledoc """
  An open TODO that a search hides keeps the cursor (Q-027) with no row of
  its own. When it stops being the open TODO, by the pane's × or by
  deleting it, the cursor has to land somewhere, but the list must stay
  where the wheel put it: a click at the same spot hits the same TODO.

  From QA B-356 (shift 20261017-171001): with the pane on "Water the
  plants", a search for "Bulk" and the list scrolled down, closing the pane
  and ticking a row (or deleting the open TODO in the pane) sent the cursor
  to row 1 and the list chased it to the top, so the next click at the same
  spot ticked another TODO (B-164's rule: the list chases only a moved
  cursor).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 60
  @checkbox_x 16

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "a hidden cursor that lands again leaves the list where it was",
    description: "search away the open TODO, scroll, then × and tick, or delete it",
    tags: [:list, :details, :search, :scroll, :mouse] do
    scenario "the pane's × then two ticks at one spot" do
      given_ "the pane on \"Water the plants\", a search for Bulk, the list scrolled", context do
        %{unscrolled: unscrolled} = hide_open_and_scroll!()
        {:ok, Map.put(context, :unscrolled, unscrolled)}
      end

      when_ "the pane is closed with its ×", context do
        AppReset.click_element_at!(:close_details)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "two ticks at the same spot complete and reopen the same TODO", context do
        same_spot_twice!(context.unscrolled)
        {:ok, context}
      end
    end

    scenario "deleting the hidden open TODO in its pane" do
      given_ "the pane on \"Water the plants\", a search for Bulk, the list scrolled", context do
        %{water: water, unscrolled: unscrolled} = hide_open_and_scroll!()
        {:ok, Map.merge(context, %{water: water, unscrolled: unscrolled})}
      end

      when_ "a row is ticked, then the open TODO deleted from its pane", context do
        done_before = done_uuids()
        meant = AppReset.drawn_row!(2)
        {x, y} = AppReset.row_point!(meant, @checkbox_x)
        Probes.click(x, round(y))

        assert AppReset.wait_for_todos(fn _ -> MapSet.size(ticked(done_before)) == 1 end),
               "the checkbox click completed nothing"

        [ticked] = MapSet.to_list(ticked(done_before))

        title = Enum.find_value(AppReset.todos().all, &(&1.uuid == ticked && &1.title))

        assert title == meant, "the press meant for #{inspect(meant)} ticked #{inspect(title)}"
        assert_scrolled!(ticked, context.unscrolled)
        AppReset.click_element_at!(:delete_todo)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        assert AppReset.wait_for_on_screen?([:confirm_delete_yes])
        Probes.click_element("confirm_delete_yes")

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.water))
               end),
               "the delete did not happen"

        Process.sleep(800)
        {:ok, Map.merge(context, %{done_before: done_before, ticked: ticked, y: round(y)})}
      end

      then_ "a click at the same spot reopens the TODO ticked there", context do
        Probes.click(@checkbox_x, context.y)

        assert AppReset.wait_for_todos(fn _ -> done_uuids() == context.done_before end),
               "the click at the same spot hit another row: the list moved under " <>
                 "the pointer (cursor now on #{cursor_title()}, first tick: " <>
                 "#{title_of(context.ticked)})"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  defp hide_open_and_scroll! do
    AppReset.reset_view!()
    TodoStore.set_filter(:all)
    TodoStore.set_sort(:default)
    assert AppReset.wait_for_todos(fn todos -> todos.sort == :default and todos.search == "" end)
    Process.sleep(800)

    assert AppReset.wait_for_text?("Water the plants")
    AppReset.click_todo!("Water the plants")
    water = AppReset.todo!("Water the plants").uuid
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == water end)

    AppReset.focus_field!(:search_field)
    Process.sleep(200)
    Keyboard.type("Bulk")
    assert AppReset.wait_for_todos(fn todos -> todos.search == "Bulk" end)
    assert AppReset.wait_for_todos(fn todos -> todos.cursor == water end)
    Process.sleep(600)

    # What the third row holds before the wheel: the first tick must not
    # land on it, or the wheel moved nothing and B-356's jump to the top
    # could not be seen (QA B-412).
    unscrolled = Enum.at(AppReset.todos().visible, 2).uuid

    AppReset.scroll_list(-12)
    Process.sleep(400)
    %{water: water, unscrolled: unscrolled}
  end

  defp same_spot_twice!(unscrolled) do
    done_before = done_uuids()
    meant = AppReset.drawn_row!(2)
    {x, y} = AppReset.row_point!(meant, @checkbox_x)
    Probes.click(x, round(y))

    assert AppReset.wait_for_todos(fn _ -> MapSet.size(ticked(done_before)) == 1 end),
           "the checkbox click completed nothing"

    [ticked] = MapSet.to_list(ticked(done_before))

    title = Enum.find_value(AppReset.todos().all, &(&1.uuid == ticked && &1.title))

    assert title == meant, "the press meant for #{inspect(meant)} ticked #{inspect(title)}"
    assert_scrolled!(ticked, unscrolled)
    Process.sleep(800)
    Probes.click(@checkbox_x, round(y))

    assert AppReset.wait_for_todos(fn _ -> done_uuids() == done_before end),
           "the second click at the same spot hit another row: the list moved under " <>
             "the pointer (cursor now on #{cursor_title()}, first tick: #{title_of(ticked)})"

    AppReset.reset_view!()
  end

  defp assert_scrolled!(ticked, unscrolled) do
    refute ticked == unscrolled,
           "the first tick hit #{title_of(ticked)}, the third row before the wheel: " <>
             "the list was at its top, so the wheel moved nothing (or it jumped back)"
  end

  defp ticked(before), do: MapSet.difference(done_uuids(), before)

  defp done_uuids do
    AppReset.todos().all
    |> Enum.filter(&(to_string(&1.status) == "done"))
    |> MapSet.new(& &1.uuid)
  end

  defp cursor_title, do: title_of(AppReset.todos().cursor)

  defp title_of(uuid) do
    case Enum.find(AppReset.todos().all, &(&1.uuid == uuid)) do
      nil -> inspect(uuid)
      todo -> inspect(todo.title)
    end
  end
end
