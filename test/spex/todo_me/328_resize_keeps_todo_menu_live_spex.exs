defmodule TodoMe.ResizeKeepsTodoMenuLiveSpex do
  @moduledoc """
  A window resize keeps the TODO menu's cursor rows live.

  The tools bar handed its IconMenu the rows as first built (at boot, with
  no cursor, the cursor rows greyed), and a resize that moved the menubar
  re-initialised the widget from them: with a TODO open, Open, Edit,
  Complete / reopen and Delete stayed greyed and a press on Edit TODO did
  nothing (QA B-457, shift 20261019-072001).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @title "Write TodoMe spex"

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

  spex "TODO menu after a resize",
    description: "Edit TODO in the menubar still edits after the window is resized",
    tags: [:menubar, :resize, :mouse] do
    scenario "a TODO open, the window shrunk and grown again" do
      given_ "a TODO opened by a row press", context do
        AppReset.reset!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(800)
        assert AppReset.wait_for_text?(@title)
        Process.sleep(300)
        AppReset.click_todo!(@title)
        uuid = AppReset.todo!(@title).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@title)} did not open it"

        Process.sleep(400)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the window is resized and TODO → Edit TODO pressed", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(1_000)
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_000)
        AppReset.click_element_at!("icon_menu_todo")
        Process.sleep(600)
        {x, y} = row_centre!("icon_menu_todo_menu_edit_todo")
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the editor is open on that TODO", context do
        view = AppReset.wait_for_view(&(&1.editing? && &1))

        if !view do
          flunk("Edit TODO did nothing after the resize: #{inspect(AppReset.view())}")
        end

        assert view.selected_uuid == context.uuid
        {:ok, context}
      end
    end
  end

  defp row_centre!(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{left: x, top: y, width: w, height: h} ->
        {x + w / 2, y + h / 2}

      nil when tries > 0 ->
        Process.sleep(150)
        row_centre!(row_id, tries - 1)

      nil ->
        raise "menu row #{inspect(row_id)} is not registered"
    end
  end

  defp row_bounds(row_id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if to_string(id) == row_id do
        bounds = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(bounds, "left") || Map.get(bounds, :left),
          top: Map.get(bounds, "top") || Map.get(bounds, :top),
          width: Map.get(bounds, "width") || Map.get(bounds, :width),
          height: Map.get(bounds, "height") || Map.get(bounds, :height)
        }
      end
    end)
  end
end
