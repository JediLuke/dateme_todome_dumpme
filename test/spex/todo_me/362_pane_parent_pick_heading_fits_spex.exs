defmodule TodoMe.PaneParentPickHeadingFitsSpex do
  @moduledoc """
  The details pane's "Make subtask of…" choices keep their heading inside
  their box in a 960×640 window, where the box is at its narrowest; at 1680
  the heading is still the whole "Make subtask of — click".

  From QA F-045 / T-164 (shift 20261123-152401): at 960 the box is ~170 px
  wide and the 23-character heading, drawn 10 px in, put its last letter
  across the box's right border. The TODO is opened by a row press, the
  field pressed and the query typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # Theme.font_size(:small), the box's type size; its text starts 10 px in.
  @size 12
  @inset 10
  @open "Old idea"
  @query "cobalt exp"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      AppReset.reset!()

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    assert element, "no #{inspect(id)} on screen"
    b = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    {get.(:left), get.(:top), get.(:width), get.(:height)}
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  defp open_and_query!(width, height) do
    ViewportResizer.resize(width, height)
    Process.sleep(900)
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@open), "#{inspect(@open)} is not in the list"
    Process.sleep(300)
    AppReset.click_todo!(@open)
    uuid = AppReset.todo!(@open).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(@open)} did not open it in the pane"

    assert AppReset.wait_for_on_screen?([:parent_pick_field]), "no make subtask of… field"
    Process.sleep(300)
    AppReset.click_element_at!(:parent_pick_field)
    Process.sleep(300)
    Keyboard.type(@query)
    assert AppReset.wait_for_on_screen?([:parent_pick_0]), "typing #{@query} listed no TODOs"
    Process.sleep(300)
  end

  defp heading do
    found = Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/subtask of —/i))
    assert found, "no choices heading drawn: #{inspect(ScenicMcp.Query.rendered_text_list())}"
    found
  end

  spex "The pane's Make subtask of… heading fits its box",
    description: "at 960×640 the choices' heading stays inside the box's border",
    tags: [:subtasks, :details, :resize] do
    scenario "960×640: the heading is cut to the box" do
      given_ "a TODO open in the pane, 960×640", context do
        open_and_query!(960, 640)
        {:ok, context}
      end

      then_ "the heading is drawn inside the box", context do
        text = heading()
        {_left, _top, width, _height} = bounds(:parent_pick_box)

        assert @inset + text_width(text) <= width - @inset,
               "#{inspect(text)} is #{round(text_width(text))} px from #{@inset} px in, " <>
                 "in a #{round(width)} px box"

        {:ok, context}
      end
    end

    scenario "1680×1005: the whole heading still reads" do
      given_ "a TODO open in the pane, 1680×1005", context do
        open_and_query!(1680, 1005)
        {:ok, context}
      end

      then_ "the heading is the whole one", context do
        assert heading() == "Make subtask of — click"
        {:ok, context}
      end
    end
  end
end
