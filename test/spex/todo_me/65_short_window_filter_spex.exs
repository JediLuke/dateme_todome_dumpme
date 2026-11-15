defmodule TodoMe.ShortWindowFilterSpex do
  @moduledoc """
  The toolbar's Filter list in a short window: every preset is on screen,
  clear of the status bar, and can be picked where it is drawn.

  From QA B-086 (shift 20261013-231001): the bar's lists always opened
  downward, so in a 500px window the fourteen presets ran past the bottom —
  "Done" under the status bar and "Cancelled" below the window edge.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @height 500
  # Theme.height(:status_bar); the spex boundary cannot see the GUI.
  @status_bar 26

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

  spex "Filter list in a short window",
    description: "the last preset is above the status bar and clickable",
    tags: [:filter, :resize] do
    scenario "Cancelled at 1680×500" do
      when_ "the window is 500 high", context do
        ViewportResizer.resize(1680, @height)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the Filter list is opened", context do
        {cx, cy} = AppReset.click_element_at!(:filter_select)
        Process.sleep(500)
        # Registered bounds are bar-local; the click came back in window
        # coordinates, so the control's two positions give the bar offset.
        control = bounds!(:filter_select)
        dx = cx - (control.left + control.width / 2)
        dy = cy - (control.top + control.height / 2)
        first = bounds!({:dropdown_option, :filter_select, 0})
        last = bounds!({:dropdown_option, :filter_select, 13})

        {:ok,
         Map.merge(context, %{
           first_row: %{first | left: first.left + dx, top: first.top + dy},
           last_row: %{last | left: last.left + dx, top: last.top + dy}
         })}
      end

      then_ "every row is inside the window, above the status bar", context do
        assert context.first_row.top >= 0,
               "Top priority starts at y=#{context.first_row.top}, above the window"

        %{top: top, height: height} = context.last_row

        assert top + height <= @height - @status_bar,
               "Cancelled ends at y=#{top + height}; the status bar starts at #{@height - @status_bar}"

        {:ok, context}
      end

      when_ "Cancelled is clicked where it is drawn", context do
        %{left: left, top: top, width: width, height: height} = context.last_row
        Probes.click(round(left + width / 2), round(top + height / 2))
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the list shows the cancelled TODOs", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "status:cancelled" and
                   Enum.map(todos.visible, & &1.title) == ["Cancelled thing"]
               end)

        {:ok, context}
      end
    end
  end

  defp bounds!(wanted) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if id == wanted or to_string_safe(id) == printed(wanted) do
        bounds = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(bounds, "left") || Map.get(bounds, :left),
          top: Map.get(bounds, "top") || Map.get(bounds, :top),
          width: Map.get(bounds, "width") || Map.get(bounds, :width),
          height: Map.get(bounds, "height") || Map.get(bounds, :height)
        }
      end
    end) || raise "#{inspect(wanted)} is not registered — is the list open?"
  end

  defp to_string_safe(value) when is_binary(value), do: value
  defp to_string_safe(value), do: inspect(value)

  defp printed(wanted) when is_atom(wanted), do: Atom.to_string(wanted)
  defp printed(wanted), do: inspect(wanted)
end
