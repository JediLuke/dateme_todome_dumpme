defmodule TodoMe.ShortWindowPrioritySpex do
  @moduledoc """
  The details pane's Priority list in a short window: every option is on
  screen and can be picked.

  From QA B-051 (shift 20261013-135001): eleven rows fit neither below nor
  above the control in a 600px window, and the list opened upward anyway —
  "No priority" and P1 were drawn above the top of the window, P5 and P8
  under the toolbar.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @height 600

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

  spex "Priority list in a short window",
    description: "the top option is on screen and clickable",
    tags: [:details, :resize, :metadata] do
    scenario "No priority at 1680×600" do
      when_ "the window is 600 high and a P13 TODO is open", context do
        ViewportResizer.resize(1680, @height)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!("Plan the cobalt expedition")
        assert priority_of(todo) == 13
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the Priority list is opened", context do
        {cx, cy} = AppReset.click_element_at!(:priority_select)
        Process.sleep(500)
        # Registered bounds are pane-local; the click came back in window
        # coordinates, so the control's two positions give the pane offset.
        control = bounds!(:priority_select)
        dx = cx - (control.left + control.width / 2)
        dy = cy - (control.top + control.height / 2)
        row = bounds!({:dropdown_option, :priority_select, 0})
        {:ok, Map.put(context, :top_row, %{row | left: row.left + dx, top: row.top + dy})}
      end

      then_ "its first row, No priority, is inside the window", context do
        %{top: top, height: height} = context.top_row
        assert top >= 0, "No priority starts at y=#{top}, above the window"
        assert top + height <= @height
        {:ok, context}
      end

      when_ "No priority is clicked where it is drawn", context do
        %{left: left, top: top, width: width, height: height} = context.top_row
        Probes.click(round(left + width / 2), round(top + height / 2))
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the priority is cleared", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && priority_of(todo) == nil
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

  defp priority_of(%{meta: [meta | _rest]}) when is_map(meta), do: Map.get(meta, "priority")
  defp priority_of(_todo), do: nil
end
