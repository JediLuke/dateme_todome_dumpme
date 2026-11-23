defmodule TodoMe.OpenRowFillSpex do
  @moduledoc """
  The TODO open in the details pane is told apart on the list by its fill,
  `selected`, and neither the pointer nor the cursor repaints it.

  From the review of T-53 part 2 (reviewer 20261124-013601): the open row
  was a 2 px `selected` stroke, which at night is 1.21:1 on a card, so a
  hovered row and the open row looked the same. DESIGN.md "Hover, cursor and
  open, together" (designer 20261124-015201): the open TODO is a `selected`
  fill, a hover or the cursor on it leaves it so, every other row is
  `card_hover` under the pointer, and the outline is never a state.

  Night values (the test build runs at night): `selected` {52, 64, 90},
  `card_hover` {54, 58, 71}, `card` {48, 51, 63}. A fill counts only as a
  band at least six lines tall (`Png.fill_bands/5`), so outlines and glyph
  edges do not.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Png, Screenshot}

  @selected {52, 64, 90}
  @card_hover {54, 58, 71}
  @card {48, 51, 63}
  # Columns across a list row, right of the checkbox and the caret.
  @xs 60..420//12

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "The open row is a selected fill that a hover does not repaint",
    tags: [:list, :hover, :mouse, :details] do
    scenario "open a row by a press, then rest the pointer on another row and on it" do
      given_ "the fixture on the list, first three rows known", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        [open, hovered, plain | _] = Enum.map(AppReset.todos().visible, & &1.title)
        {:ok, Map.merge(context, %{open: open, hovered: hovered, plain: plain})}
      end

      when_ "the first row is pressed and the pointer rests on the second", context do
        AppReset.click_todo!(context.open)
        uuid = AppReset.todo!(context.open).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        Probes.send_mouse_move(240, AppReset.row_y!(context.hovered))
        Process.sleep(500)
        {:ok, path} = Screenshot.take!("/tmp/spex368_hover_other.png", 100)
        {:ok, Map.merge(context, %{uuid: uuid, shot: Png.decode!(path)})}
      end

      then_ "open is selected, hovered is card_hover, plain is card", context do
        assert band?(context.shot, @selected, context.open),
               "the open row #{inspect(context.open)} is not filled `selected`"

        refute band?(context.shot, @card_hover, context.open),
               "the open row wears the hover's fill too"

        assert band?(context.shot, @card_hover, context.hovered),
               "the row under the pointer is not lit"

        refute band?(context.shot, @selected, context.hovered),
               "the hovered row looks open"

        assert band?(context.shot, @card, context.plain),
               "a plain row is not its rest fill"

        {:ok, context}
      end

      when_ "the pointer moves onto the open row", context do
        Probes.send_mouse_move(240, AppReset.row_y!(context.open))
        Process.sleep(500)
        {:ok, path} = Screenshot.take!("/tmp/spex368_hover_open.png", 100)
        {:ok, Map.put(context, :shot, Png.decode!(path))}
      end

      then_ "the open row stays selected and the row it left goes back to card", context do
        assert AppReset.view().selected_uuid == context.uuid

        assert band?(context.shot, @selected, context.open),
               "a hover repainted the open row"

        refute band?(context.shot, @card_hover, context.open),
               "the open row took the hover's fill"

        assert band?(context.shot, @card, context.hovered),
               "the row the pointer left kept its hover"

        {:ok, context}
      end
    end
  end

  defp band?(png, colour, title) do
    y = round(AppReset.row_y!(title))

    png
    |> Png.fill_bands(colour, @xs, (y - 10)..(y + 10), tolerance: 4)
    |> Enum.any?()
  end
end
