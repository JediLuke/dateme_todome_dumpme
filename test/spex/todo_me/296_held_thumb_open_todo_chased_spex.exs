defmodule TodoMe.HeldThumbOpenTodoChasedSpex do
  @moduledoc """
  The list's scrollbar thumb, held still with the details pane open, keeps
  the list where the pointer put it when another client's write re-sorts
  the open TODO off screen: the list does not chase the open TODO from
  under the held thumb, and the next press lands on the row that was drawn
  there.

  From QA B-409 (shift 20261018-140001), the lead B-406's fix left: a write
  that takes the open TODO's row out of view scrolls the list after it (QA
  B-175, Q-037), on the grounds that the pointer is in the details pane.
  While the thumb is held it is on the list's scrollbar. The chase yanked
  the list (and the thumb) from under the pointer; the next move jumped it
  back, and a release without one left the rows a press would hit somewhere
  nobody had scrolled to.

  Driven with real pointer presses and releases; the rename is another
  memex client's, as B-406's.

  Since T-160 (Luke, 2026-11-23, INBOX U-155) no write chases the open
  TODO, held or not; this still guards a held pointer against the chase
  coming back.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @open "Read Widgex guide"
  @renamed "Zzzz Read Widgex guide"
  @prefix "Zz filler"
  # Near the top of the track, on the thumb of an unscrolled list.
  @thumb_y 130

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp viewport_size do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end

  spex "A held scrollbar thumb when a write re-sorts the open TODO off screen",
    description: "the list stays where the thumb put it; the next press hits the row drawn there",
    tags: [:list, :scrollbar, :memex] do
    scenario "the open TODO is renamed to sort last, below the fold" do
      given_ "#{@open} open, and the list's thumb held at the top", context do
        AppReset.reset!()
        AppReset.reset_view!()
        # Setup: enough rows that the last one is below the fold.
        MemexSeeder.write_many_as_another_client!(20, @prefix)
        assert AppReset.wait_for_text?("#{@prefix} 0001")
        Process.sleep(300)

        open = AppReset.todo!(@open).uuid
        AppReset.click_todo!(@open)

        assert AppReset.wait_for_view(&(&1.selected_uuid == open)),
               "the press on #{@open}'s row did not open it"

        assert AppReset.wait_for_todos(&(&1.cursor == open)),
               "the cursor is not on #{@open}, so no write to it is chased"

        Process.sleep(300)

        # The pane takes the right half; the list's lane is its last 12 px.
        {width, _h} = viewport_size()
        x = width / 2 - 6

        Probes.send_mouse_move(x, @thumb_y)
        Process.sleep(80)
        Probes.mouse_down(x, @thumb_y)
        Process.sleep(200)

        {:ok, Map.put(context, :x, x)}
      end

      when_ "another client renames the open TODO so it sorts last", context do
        # Setup, not the gesture under test: another client's write.
        MemexSeeder.rename_as_another_client!(@open, @renamed)
        Process.sleep(600)

        assert List.last(AppReset.todos().rows).uuid == AppReset.todo!(@renamed).uuid,
               "the rename did not sort the open TODO last"

        {:ok, context}
      end

      when_ "the thumb is let go where it was held, without a move", context do
        # A still release is the button alone, as GLFW sends it:
        # `Probes.mouse_up/2` sends a move first, and that move puts the
        # list back where the drag maps it.
        {:ok, driver} = ScenicMcp.Tools.driver_state()

        Scenic.Driver.send_input(
          driver,
          {:cursor_button, {:btn_left, 0, [], {context.x, @thumb_y}}}
        )

        Process.sleep(400)
        {:ok, context}
      end

      then_ "a press on the first row's place opens the first row", context do
        first = hd(AppReset.todos().rows).uuid
        owner = AppReset.row_owner_at(AppReset.row_point(0))

        assert owner == first,
               "a press where the list's first row was drawn hit " <>
                 "#{inspect(owner && Enum.find_value(AppReset.todos().all, &(&1.uuid == owner && &1.title)))}: " <>
                 "the list chased the open TODO from under the held thumb"

        MemexSeeder.delete_prefixed_as_another_client!(@prefix)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
