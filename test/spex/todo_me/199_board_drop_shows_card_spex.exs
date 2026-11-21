defmodule TodoMe.BoardDropShowsCardSpex do
  @moduledoc """
  A card dropped on a scrolled board column is scrolled into view there.

  From QA B-302 (shift 20261016-230001): in a short window the Untriaged
  column overflows; scrolled down by the wheel, it kept that scroll when
  "Water the plants" (P1) was dropped on it from In progress, so the card
  sorted to the top was drawn under the header or above it, out of view.
  At 800×400 the column scrolls far enough to hide it whole. Driven by the wheel
  and a real drag, with the cursor on another card (the cursor's own card
  was already followed, B-234); the check is a press on the column's first
  card slot, which must open the dropped card.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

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

  defp move_through!(points) do
    for {x, y} <- points do
      Probes.send_mouse_move(x, y)
      Process.sleep(80)
    end
  end

  spex "A dropped card shows in its new column", tags: [:kanban, :mouse, :resize] do
    scenario "Water dropped on the foot of a scrolled Untriaged column" do
      given_ "the board at 800×400 under Default, Untriaged scrolled to its foot", context do
        # Default puts P1 Water first in Untriaged once it lands there.
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        # The cursor elsewhere: a dropped cursor card already scrolled into
        # view by following the cursor (QA B-234); this one must not need it.
        guide = AppReset.todo!("Read Widgex guide")
        TodoStore.set_cursor(guide.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == guide.uuid))
        ViewportResizer.resize(800, 400)
        Process.sleep(800)
        Probes.send_scroll(0, -10, 80, 250)
        Process.sleep(500)

        water = AppReset.todo!("Water the plants")
        assert water.status == "in_progress"
        {:ok, Map.put(context, :uuid, water.uuid)}
      end

      when_ "Water is dragged from In progress onto Untriaged's foot", context do
        # In progress's first card, under the band (no title bar since T-95 part 2).
        ScenicMcp.Tools.handle_mouse_down(%{"x" => 240, "y" => 119})
        Process.sleep(150)
        move_through!([{220, 144}, {160, 280}, {100, 340}, {80, 366}])
        ScenicMcp.Tools.handle_mouse_up(%{"x" => 80, "y" => 366})

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and is_nil(&1.status)))
               end),
               "the drop did not set Water untriaged"

        Process.sleep(600)
        {:ok, context}
      end

      then_ "a press on the column's first card opens Water: it is in view", context do
        Probes.click(80, 119)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.uuid end),
               "the first card slot opened #{inspect(AppReset.view().selected_uuid)}, not Water: " <>
                 "the column kept its scroll and Water sits under the header"

        {:ok, context}
      end
    end
  end
end
