defmodule TodoMe.CalendarDayPanelLabelFitsSpex do
  @moduledoc """
  A long title listed in the calendar's day panel stays inside its row, cut
  with "…" before the right-aligned "due", and pressing the row still opens
  that TODO.

  From QA B-307 (shift 20261017-014001): the day panel drew each entry's
  title whole, so a 100-character title ran over the row's "due" and on
  past the 320 px panel's right edge. The calendar is opened with a real
  `c`, the row is pressed by mouse, and the open TODO is read from the
  store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Reconcile the quarterly expedition budget against every receipt " <>
           "in the shoebox before the auditors arrive"
  # Mirrors `CalendarPane`: the panel is 320 px wide; a row's title starts
  # 8 px in and its kind ("due") ends 8 px before the row's right edge.
  @size 12
  @inset 8
  @panel_width 320
  # The row's semantic bounds are the pane's own, not the window's, so the
  # press is aimed as spex 24 aims it: the first entry row sits 70 px under
  # the pane's padding, the pane under the title and tools bars.
  @pad 20
  @gap 20
  @min_grid_width 380
  # The band above the calendar (no title bar since T-95 part 2).
  @content_top 52

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    TodoStore.create_todo(%{title: @title, description: "calendar fixture"})

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == @title)) end),
           "the long-titled TODO was never created"

    TodoStore.set_due_date(AppReset.todo!(@title).uuid, TodoStore.today())

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == @title and &1.meta != []))
           end)

    :ok
  end

  defp field(map, key), do: Map.get(map, key) || Map.get(map, to_string(key))

  defp row_bounds(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = to_string(field(e, :id))
        String.contains?(id, "cal_entry") and String.contains?(id, uuid)
      end)

    assert element, "no day-panel row for the TODO"
    b = field(element, :bounds)
    {field(b, :left), field(b, :top), field(b, :width), field(b, :height)}
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  defp panel_x do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    @pad + max(width - 2 * @pad - @gap - @panel_width, @min_grid_width) + @gap
  end

  defp drawn_label, do: Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^Reconcile/))

  spex "A long title fits the calendar's day panel",
    description: "the day panel cuts a long title with … before \"due\", and its row opens it",
    tags: [:calendar] do
    scenario "a 100-character title due today" do
      given_ "the calendar, opened with `c`, on today", context do
        AppReset.reset_view!()
        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
        {:ok, Map.put(context, :uuid, AppReset.todo!(@title).uuid)}
      end

      then_ "the row draws the title inside the panel, ending in …, before \"due\"", context do
        assert AppReset.wait_for_text_matching?(~r/^Reconcile/),
               "today's day panel does not list the TODO"

        label = drawn_label()
        {_left, _top, width, _height} = row_bounds(context.uuid)
        assert round(width) == @panel_width, "the row is #{width} px wide, not the panel's"
        room = width - 2 * @inset - text_width("due") - @inset

        assert @inset + text_width(label) <= @inset + room,
               "#{inspect(label)} is #{round(text_width(label))} px wide in a row with " <>
                 "#{round(room)} px before \"due\""

        assert String.ends_with?(label, "…"), "the cut title has no …: #{inspect(label)}"
        {:ok, context}
      end

      when_ "the row is pressed", context do
        Probes.click(round(panel_x() + @panel_width / 2), @content_top + @pad + 70 + 12)
        {:ok, context}
      end

      then_ "the details pane opens that TODO", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)),
               "the row press opened #{inspect(AppReset.view().selected_uuid)}"

        {:ok, context}
      end
    end
  end
end
