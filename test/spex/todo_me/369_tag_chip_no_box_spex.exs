defmodule TodoMe.TagChipNoBoxSpex do
  @moduledoc """
  A row's tag chip reads the same in every state of its row (T-172, QA
  F-048; designer 20261124-043201: the chip has no fill and no stroke until
  T-104 turns tags into `#tag` text).

  Since T-53 part 2 the chip was filled `card`, the resting row's own fill:
  invisible at rest, a dark box under the pointer (`card_hover`) and on the
  open row (`selected`). So on a hovered tagged row and on the open tagged
  row, no block of `card` pixels may remain. Glyph edges cannot pass for
  one: `card` is darker in every channel than both fills, and the tag's
  `text_muted` only blends lighter. Only a block counts (six lines or more,
  each with 20 `card` pixels or more), so a one-pixel edge line is not a box.

  Night values (the test build runs at night): `card` {48, 51, 63}.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Png, Screenshot}

  @card {48, 51, 63}
  @todo_tags ["#TODO", "TODO", "#todo", "todo"]
  # Inside a list row: right of the checkbox, across the title's and the
  # chip's lines.
  @xs 40..700
  # A chip is about 100 x 20 px; a stray handful of pixels is not a box.
  @box_pixels 200
  @line_pixels 20
  @box_lines 6

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A tag chip draws no box on a hovered or open row",
    tags: [:list, :hover, :mouse, :tags] do
    scenario "open one tagged row by a press, rest the pointer on another" do
      given_ "the fixture on the list, two tagged rows known", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))

        # `#TODO` is on every TODO and never drawn: a row with a chip has
        # another tag (the fixture's dated rows carry their ISO day).
        [open, hovered | _] =
          for todo <- AppReset.todos().visible,
              Enum.reject(todo.tags, &(&1 in @todo_tags)) != [],
              do: todo.title

        {:ok, Map.merge(context, %{open: open, hovered: hovered})}
      end

      when_ "the first is pressed and the pointer rests on the second", context do
        AppReset.click_todo!(context.open)
        uuid = AppReset.todo!(context.open).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        Probes.send_mouse_move(600, AppReset.row_y!(context.hovered))
        Process.sleep(500)
        {:ok, path} = Screenshot.take!("/tmp/spex369_chip.png", 100)
        {:ok, Map.put(context, :shot, Png.decode!(path))}
      end

      then_ "neither row holds a card-coloured box", context do
        hovered = card_pixels(context.shot, context.hovered)
        open = card_pixels(context.shot, context.open)

        assert hovered < @box_pixels,
               "the hovered row #{inspect(context.hovered)} holds #{hovered} `card` pixels: a chip box"

        assert open < @box_pixels,
               "the open row #{inspect(context.open)} holds #{open} `card` pixels: a chip box"

        {:ok, context}
      end
    end
  end

  # The `card` pixels that stand in a block: lines holding at least
  # @line_pixels of them, in runs of at least @box_lines lines. A box is
  # many lines tall; a row's one-pixel edge or a glyph's rim is one line
  # (the gate at 05:39 counted exactly one 661-px line on a hovered row whose
  # chip had no box).
  defp card_pixels({width, _height, channels, pixels}, title) do
    y = round(AppReset.row_y!(title))
    {tr, tg, tb} = @card

    for y <- (y - 8)..(y + 28) do
      Enum.count(@xs, fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - tr) < 3 and abs(g - tg) < 3 and abs(b - tb) < 3
      end)
    end
    |> Enum.chunk_by(&(&1 >= @line_pixels))
    |> Enum.filter(&(length(&1) >= @box_lines and hd(&1) >= @line_pixels))
    |> List.flatten()
    |> Enum.sum()
  end
end
