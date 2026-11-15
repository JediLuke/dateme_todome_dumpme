defmodule TodoMe.DialogColumnHeadingFitsSpex do
  @moduledoc """
  The column beside the New TODO dialog (similar titles, or the TODOs
  "Make subtask of…" could hang off) keeps its heading inside its border
  at its narrowest, in a 1100×720 window.

  From QA B-187 (shift 20261015-120001): at 1100×720 the column is about
  248 px wide and "Make subtask of — click to choose" ran into its right
  border. Typed with real key presses; the field is pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # Theme.font_size(:small), the column's type size; its text starts 10 px in.
  @size 12
  @inset 10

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

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  defp drawn_heading(regex) do
    Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex))
  end

  defp assert_heading_fits!(regex) do
    assert AppReset.wait_for_text_matching?(regex), "no column heading matching #{inspect(regex)}"
    heading = drawn_heading(regex)
    {_left, _top, width, _height} = bounds(:similar_box)

    assert @inset + text_width(heading) <= width - 4,
           "#{inspect(heading)} is #{round(text_width(heading))} px from #{@inset} px in, " <>
             "in a #{round(width)} px column"
  end

  spex "The dialog's side column heading fits",
    description: "at 1100×720 the column's heading stays inside its border",
    tags: [:create, :subtasks, :resize] do
    scenario "the similar titles and the Make subtask of… candidates at 1100×720" do
      given_ "the New TODO dialog in a 1100×720 window", context do
        ViewportResizer.resize(1100, 720)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Water the plants")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        {:ok, context}
      end

      when_ "a title like an old one is typed", context do
        Keyboard.type("Water the")
        {:ok, context}
      end

      then_ "the similar titles' heading fits its column", context do
        assert_heading_fits!(~r/^Similar.*—/)
        {:ok, context}
      end

      when_ "Make subtask of… is given a query", context do
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the candidates' heading fits its column", context do
        assert_heading_fits!(~r/subtask of —/i)
        {:ok, context}
      end
    end
  end
end
