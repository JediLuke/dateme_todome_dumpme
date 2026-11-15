defmodule TodoMe.BoardCardHoverSpex do
  @moduledoc """
  A board card under a resting pointer wears the hover fill, as a list row
  does, and only while the pointer is on it.

  From QA B-306 (shift 20261017-011001, C-10's last item): a list row under
  the pointer is lit with `Theme.color(:card_hover)`, but no board card ever
  was. The card draws a `hover?`, and the board passed one, yet nothing ever
  set it: the board never asked for the pointer's position. Driven by real
  pointer moves; the check is the screen, since a hover is only visual.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, Screenshot}

  # Untriaged's third card ("Write TodoMe spex" under Default) spans about
  # y 283-345 in the 1680×1005 window; its neighbours sit 70 px either side.
  @card_y 283..345
  @above_y 213..275

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A board card under the pointer is lit", tags: [:kanban, :hover, :mouse] do
    scenario "the pointer rests on an Untriaged card, then leaves the board's cards" do
      given_ "the fixture on the board, the cursor in another column", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        # The cursor's own fill is not the hover's; keep it out of Untriaged.
        water = AppReset.todo!("Water the plants")
        TodoStore.set_cursor(water.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == water.uuid))
        Probes.send_mouse_move(900, 700)
        Process.sleep(500)
        {:ok, context}
      end

      when_ "the pointer rests on Untriaged's third card", context do
        Probes.send_mouse_move(200, 320)
        Process.sleep(400)
        {:ok, path} = Screenshot.take!("/tmp/spex202_lit.png", 100)
        {:ok, Map.put(context, :lit, path)}
      end

      then_ "that card, and no other, wears the hover fill", context do
        assert hover_colour_present?(context.lit, @card_y),
               "no hover fill on the board card under the pointer, while a list " <>
                 "row under it is lit (QA B-306)"

        refute hover_colour_present?(context.lit, @above_y),
               "the card above the pointer is lit too"

        {:ok, context}
      end

      when_ "the pointer moves to the empty foot of the column", context do
        Probes.send_mouse_move(200, 800)
        Process.sleep(400)
        {:ok, path} = Screenshot.take!("/tmp/spex202_gone.png", 100)
        {:ok, Map.put(context, :gone, path)}
      end

      then_ "no card is lit", context do
        refute hover_colour_present?(context.gone, 140..500),
               "the hover fill stayed on the card the pointer left"

        {:ok, context}
      end
    end
  end

  # As spex 147: more than half the sample columns on one line must match
  # `Theme.color(:card_hover)` {84, 87, 112}, since a lone match is a
  # glyph's anti-aliased edge (QA B-177). Untriaged's cards span x≈5-330.
  defp hover_colour_present?(path, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.count(40..310//15, fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - 84) < 6 and abs(g - 87) < 6 and abs(b - 112) < 6
      end) >= 10
    end)
  end
end
