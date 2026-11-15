defmodule TodoMe.NewSubtaskButtonInMarginSpex do
  @moduledoc """
  In an 800 px window the pane's "New subtask…" button keeps the pane's
  right margin.

  From QA B-353 (shift 20261017-160001): the subtask field (240), its gap
  (10) and a 130 px button take 380 px, but an 800 px window's pane has
  360 inside its 20 px margins, so the button ran to the window's edge
  (x≈800) while the description box and the Planned box stop at 780. The
  check is a press 5 px inside the window's right edge on the button's
  row, which must not open the New TODO dialog, and a press on the
  button's centre, which still must.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @todo "Write TodoMe spex"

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

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  spex "New subtask… keeps the pane's margin in an 800 px window",
    tags: [:details, :subtasks, :resize, :mouse] do
    scenario "800×700, a TODO open in the pane" do
      given_ "the window at 800×700 and a TODO open", context do
        ViewportResizer.resize(800, 700)
        Process.sleep(1_000)
        AppReset.click_todo!(@todo)
        assert AppReset.wait_for_view(&(&1.selected_uuid == AppReset.todo!(@todo).uuid))
        Process.sleep(600)
        {:ok, context}
      end

      when_ "a press lands 5 px inside the window's right edge on the button's row",
            context do
        {_x, y} = screen_centre!(:new_subtask)
        Probes.click(795, round(y))
        Process.sleep(600)
        {:ok, Map.put(context, :row_y, y)}
      end

      then_ "no dialog opens: the button stops at the pane's margin", context do
        assert AppReset.view().dialog == nil,
               "a press at x 795 opened #{inspect(AppReset.view().dialog)}: New subtask… " <>
                 "runs to the window's edge, past the pane's 20 px margin"

        {:ok, context}
      end

      when_ "the button's centre is pressed", context do
        {x, y} = screen_centre!(:new_subtask)
        Probes.click(round(x), round(y))
        {:ok, context}
      end

      then_ "the New TODO dialog opens", context do
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New subtask…'s centre did not open the dialog"

        ViewStore.close_dialog()
        {:ok, context}
      end
    end
  end
end
