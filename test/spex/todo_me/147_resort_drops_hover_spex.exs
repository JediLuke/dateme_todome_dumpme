defmodule TodoMe.ResortDropsHoverSpex do
  @moduledoc """
  A row that a write moves out from under a resting pointer does not take
  the hover fill with it.

  From QA B-248 (shift 20261015-221001, C-09 pass 2): under a priority sort,
  ticking a row files it after the open ones, and its hover fill went with
  it, so the lit row was no longer the one under the pointer. B-090 settled
  the same thing for the wheel: content moving under a resting pointer
  drops the hover, and the next pointer move restores it.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Screenshot}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A re-sorted row drops its hover",
    description: "tick a row under Priority (high first) with the pointer resting on it",
    tags: [:list, :hover, :sort] do
    scenario "the ticked row moves down; the fill does not follow it" do
      given_ "the fixture under Priority (high first), no row highlighted", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:priority_high)
        TodoStore.set_cursor(nil)

        assert AppReset.wait_for_todos(fn snap ->
                 snap.sort == :priority_high and snap.cursor == nil and
                   hd(snap.visible).title == "Water the plants"
               end),
               "the store never put \"Water the plants\" (in progress, P1) first"

        {:ok, context}
      end

      when_ "the pointer rests on the first row and ticks its checkbox", context do
        Probes.send_mouse_move(400, 135)
        Process.sleep(300)
        {:ok, lit} = Screenshot.take!("/tmp/spex147_lit.png", 100)

        # The probe must see a hover before its silence means anything.
        assert hover_colour_present?(lit, 112..160),
               "the probe found no hover fill on the row under the pointer, " <>
                 "so it cannot tell a stale hover from none"

        AppReset.click_checkbox!("Water the plants")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.find(snap.all, &(&1.title == "Water the plants")).status == "done" and
                   hd(snap.visible).title != "Water the plants"
               end),
               "the checkbox press did not complete \"Water the plants\" and file it lower"

        Process.sleep(300)
        {:ok, context}
      end

      then_ "no row below the pointer is lit (QA B-248)", context do
        {:ok, path} = Screenshot.take!("/tmp/spex147_stale.png", 100)

        refute hover_colour_present?(path, 170..700),
               "the hover fill went down the list with the ticked row while the " <>
                 "pointer stayed on the first row, so the lit row is not the one " <>
                 "a click would hit"

        {:ok, context}
      end
    end
  end

  # As spex 25: the hover fill is `Theme.color(:card_hover)` {84, 87, 112};
  # more than half the 21 sample columns on one line must match, since a
  # lone match is a glyph's anti-aliased edge (QA B-177).
  defp hover_colour_present?(path, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.count(100..600//25, fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - 84) < 6 and abs(g - 87) < 6 and abs(b - 112) < 6
      end) >= 11
    end)
  end
end
