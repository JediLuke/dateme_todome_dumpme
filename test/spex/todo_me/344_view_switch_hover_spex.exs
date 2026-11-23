defmodule TodoMe.ViewSwitchHoverSpex do
  @moduledoc """
  Hover on the band's view switch (shell spec §3 and §7 item 10; T-95 part
  1b-3): an off segment under the pointer draws its label in `text`, as the
  lit one does, and goes back to `text_muted` when the pointer leaves it.

  Which colour a label was painted is a pixel fact, so it is read from a
  screenshot: the brightest pixel inside a segment. A label in `text`
  (night 232, 233, 239) has glyph cores brighter than one in `text_muted`
  (night 163, 166, 181; DESIGN.md's amended 170, 173, 188), whatever the
  anti-aliasing does at the edges. Segments are found by their registered
  bounds, not by fixed points.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, Png, ViewportResizer}

  # Between the two night label colours' brightest channels (`text` 239,
  # `text_muted` 181, or 188 once DESIGN.md's amended value lands), with room
  # either side. The spex can't see `GUI`, so they are named literally.
  @lit 220
  @muted 205

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> ViewportResizer.resize(1680, 1005) end)
    :ok
  end

  spex "Hover on the view switch",
    description: "an off segment under the pointer lights its label; leaving puts it back",
    tags: [:journey, :toolbar] do
    scenario "the pointer over Board, then away" do
      given_ "the list, the pointer resting on Board", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        Probes.send_mouse_move(400, 600)
        Process.sleep(300)
        {x, y} = AppReset.element_point!(:view_seg_kanban)
        Probes.send_mouse_move(x, y)
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_hover_board.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "Board's label is drawn in the lit colour, Calendar's still muted", context do
        board = brightest(context.shot, :view_seg_kanban)
        calendar = brightest(context.shot, :view_seg_calendar)
        assert board >= @lit, "the pointer is on Board and its label is not lit: #{board}"
        assert calendar <= @muted, "Calendar is lit with the pointer on Board: #{calendar}"
        assert AppReset.view().mode == :list, "a hover changed the view"
        {:ok, context}
      end

      when_ "the pointer moves off the band, onto the list", context do
        Probes.send_mouse_move(400, 600)
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_hover_away.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "Board's label is muted again", context do
        board = brightest(context.shot, :view_seg_kanban)
        assert board <= @muted, "Board stayed lit after the pointer left it: #{board}"
        {:ok, context}
      end
    end

    # §7 item 10 (a): nothing in the band lights under a scrim, and the
    # segment under a pointer that has not moved lights as the scrim goes.
    scenario "a dialog comes up and goes with the pointer resting on Board" do
      given_ "the list, the pointer resting on Board, its label lit", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        Probes.send_mouse_move(400, 600)
        Process.sleep(300)
        {x, y} = AppReset.element_point!(:view_seg_kanban)
        Probes.send_mouse_move(x, y)
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_scrim_before.png")
        board = brightest(shot, :view_seg_kanban)
        assert board >= @lit, "the pointer is on Board and its label is not lit: #{board}"
        {:ok, Map.put(context, :at, {x, y})}
      end

      when_ "New TODO is opened by its key, the pointer not moving", context do
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n did not open New TODO"
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_scrim_up.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "under the scrim Board is no brighter than the muted Calendar", context do
        board = brightest(context.shot, :view_seg_kanban)
        calendar = brightest(context.shot, :view_seg_calendar)

        assert board <= calendar + 15,
               "Board stayed lit under the scrim: #{board} against Calendar's #{calendar}"

        {:ok, context}
      end

      when_ "the pointer moves within Board, then Esc closes the dialog", context do
        {x, y} = context.at
        Probes.send_mouse_move(x + 2, y)
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not close New TODO"
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_scrim_gone.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "Board lights under the resting pointer, Calendar stays muted", context do
        board = brightest(context.shot, :view_seg_kanban)
        calendar = brightest(context.shot, :view_seg_calendar)
        assert board >= @lit, "the scrim went and Board under the pointer is not lit: #{board}"
        assert calendar <= @muted, "Calendar is lit with the pointer on Board: #{calendar}"
        assert AppReset.view().mode == :list, "the dialog's keys changed the view"
        {:ok, context}
      end
    end

    # §7 item 10 (c): the band laid out again under a resting pointer lights
    # the segment the pointer is over now, not the one it was over.
    scenario "the window is resized with the pointer resting on Board" do
      given_ "the list at 1680 wide, the pointer resting on Board, its label lit", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        Probes.send_mouse_move(400, 600)
        Process.sleep(300)
        {x, y} = AppReset.element_point!(:view_seg_kanban)
        Probes.send_mouse_move(x, y)
        Process.sleep(400)
        {:ok, shot} = screenshot("/tmp/spex344_resize_before.png")
        board = brightest(shot, :view_seg_kanban)
        assert board >= @lit, "the pointer is on Board and its label is not lit: #{board}"
        {:ok, Map.put(context, :at, {x, y})}
      end

      # 1100, not 1280: since T-97 part 2 the band holds no icon menu and
      # needs about 1207 px whole, so at 1200 the switch moved 7 px and never
      # left Board. At 1100 it moves about 107, putting Calendar under it.
      when_ "the window is made 1100 wide, the pointer not moving", context do
        ViewportResizer.resize(1100, 800)
        Process.sleep(900)
        {:ok, shot} = screenshot("/tmp/spex344_resize_after.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "the segment now under the pointer is lit, and Board is not", context do
        now_under = Enum.find([:view_seg_list, :view_seg_calendar], &inside?(context.at, &1))
        assert now_under, "the band did not move another segment under #{inspect(context.at)}"
        lit = brightest(context.shot, now_under)
        board = brightest(context.shot, :view_seg_kanban)
        assert lit >= @lit, "#{now_under} is under the resting pointer and not lit: #{lit}"
        assert board <= @muted, "Board stayed lit after the band moved away from it: #{board}"
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        {:ok, context}
      end
    end
  end

  defp screenshot(path), do: TodoMe.TestHelpers.Screenshot.take!(path, 400)

  # The brightest channel of any pixel inside the segment's rectangle.
  defp brightest(path, id) do
    {left, top, width, height} = AppReset.element_rect!(id)
    {shot_width, _height, channels, pixels} = Png.decode!(path)

    for y <- round(top + 2)..round(top + height - 3),
        x <- round(left + 2)..round(left + width - 3),
        reduce: 0 do
      best ->
        offset = (y * shot_width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        Enum.max([best, r, g, b])
    end
  end

  defp inside?({x, y}, id) do
    {left, top, width, height} = AppReset.element_rect!(id)
    x >= left and x < left + width and y >= top and y < top + height
  end
end
