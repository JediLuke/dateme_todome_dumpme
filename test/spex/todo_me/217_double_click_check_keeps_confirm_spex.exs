defmodule TodoMe.DoubleClickCheckKeepsConfirmSpex do
  @moduledoc """
  A double-click on a pane subtask's check that opens the complete confirm
  leaves the confirm asking.

  From QA B-326 (shift 20261017-060001, P2-03 pass 2, mouse only): in a
  1280×800 frame the centred confirm's Just this one lies over the details
  pane's subtask checks, so the second press of the double-click that
  opened it pressed that button, and the TODO was completed without the
  question ever being seen. B-154 had guarded only the scrim. Real presses
  60 ms apart; asserted against the stores.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @parent "Water the plants"
  @kid "Kid with an open step"
  @grandkid "The open step"
  # The kid's check, the pane's first subtask row, in a 1280×800 frame.
  @check {667, 466}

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

  spex "A double-clicked subtask check leaves its confirm asking",
    description: "the second press does not answer the question it raised",
    tags: [:details, :subtasks, :complete, :mouse, :resize] do
    scenario "Just this one under the pointer is not pressed" do
      given_ "a 1280×800 window, the parent open, its kid with an open subtask", context do
        seed!()
        ViewportResizer.resize(1280, 800)
        Process.sleep(800)
        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(&(&1.selected_uuid == AppReset.todo!(@parent).uuid))
        Process.sleep(500)
        {:ok, context}
      end

      when_ "the kid's check is double-clicked", context do
        {x, y} = @check
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the confirm is still asking and the kid is still open", context do
        assert AppReset.todo!(@kid).status != "done",
               "the second press answered the confirm: #{inspect(@kid)} is done"

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "no confirm is open: the double-click missed the check"

        {:ok, context}
      end

      and_ "a deliberate press there later answers Just this one", context do
        # Proves Just this one really lay under the pointer: the spex is not
        # passing because the second press hit nothing.
        {x, y} = @check
        Probes.click(x, y)

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.find(snap.all, &(&1.title == @kid)).status == "done"
               end),
               "Just this one was not under the pointer"

        assert AppReset.todo!(@grandkid).status != "done"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field.
  defp seed! do
    AppReset.reset!()
    AppReset.reset_view!()
    TodoStore.add_subtask(AppReset.todo!(@parent).uuid, @kid)
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @kid end))
    TodoStore.add_subtask(AppReset.todo!(@kid).uuid, @grandkid)
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @grandkid end))
    Process.sleep(300)
  end
end
