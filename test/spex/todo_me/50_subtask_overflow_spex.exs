defmodule TodoMe.SubtaskOverflowSpex do
  @moduledoc """
  Every subtask can be reached from its parent, however many it has.

  From QA B-053 (shift 20261013-142001): the pane drew the first four
  children and an inert "+ N more", so a fifth child could be neither
  ticked nor opened from its parent, and one just added never appeared.
  The rows are now a window of four: an add brings the new child into it,
  "+ N more" / "N earlier" page it, and the wheel moves it a row a notch
  (QA B-107).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Write TodoMe spex"
  @titles ~w(one two three four five six)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Subtask overflow", description: "children past the fourth", tags: [:details, :subtasks] do
    scenario "six subtasks typed into the pane" do
      when_ "six subtasks are added from the parent's pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == parent.uuid end)
        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)

        for title <- @titles do
          Keyboard.type(title)
          Process.sleep(200)
          Keyboard.chord(:key_enter)

          assert AppReset.wait_for_todos(fn todos ->
                   Enum.any?(children(todos, parent.uuid), &(&1.title == title))
                 end),
                 "subtask #{inspect(title)} was not filed"
        end

        Process.sleep(600)
        {:ok, Map.put(context, :parent, parent)}
      end

      then_ "the one just added is in the pane: the fourth row's box ticks it", context do
        click_check(3)
        assert_done(context, "six", "the fourth row's checkbox did not tick the newest child")
        {:ok, context}
      end

      then_ "\"2 earlier\" pages back: the first row is the first child", context do
        click_pager(:less)
        click_check(0)
        assert_done(context, "one", "after \"earlier\" the first row was not \"one\"")
        {:ok, context}
      end

      then_ "\"+ 2 more\" pages forward again: the third row is the fifth child", context do
        click_pager(:more)
        click_check(2)
        assert_done(context, "five", "after \"+ 2 more\" the third row was not \"five\"")
        {:ok, context}
      end

      then_ "closed and reopened: the window starts at the first child again", context do
        # By the pane's × and Enter on the list cursor: a child's row click
        # scrolled the list, so row positions are no longer the fixture's.
        {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)
        Probes.click(w - 27, 137)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.parent.uuid end)
        Process.sleep(600)

        # "one" was ticked above: the first row's box now unticks it.
        click_check(0)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(children(todos, context.parent.uuid), fn todo ->
                   todo.title == "one" and todo.status != "done"
                 end)
               end),
               "reopened, the first row was not \"one\""

        {:ok, context}
      end

      then_ "the wheel over the rows moves the window a row a notch", context do
        # QA B-107: the wheel did nothing, so a long list was only reachable
        # a page of four at a time. Two notches down: "three" is first.
        wheel_rows(-2)
        click_check(0)
        assert_done(context, "three", "two notches down, the first row was not \"three\"")

        # One notch up: "two" is first.
        wheel_rows(1)
        click_check(0)
        assert_done(context, "two", "a notch back up, the first row was not \"two\"")
        {:ok, context}
      end
    end
  end

  # Real wheel notches over the second row (Scenic's wheel is positive-up).
  defp wheel_rows(notches) do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    pane_height = h - 108 - 26
    x = w / 2 + 24 + 120
    y = 108 + pane_height - 330 + 10 + 26 + 13
    Probes.send_mouse_move(x, y)
    Process.sleep(80)
    step = if notches < 0, do: -1, else: 1

    for _ <- 1..abs(notches) do
      Probes.send_scroll(0, step, x, y)
      Process.sleep(60)
    end

    Process.sleep(400)
  end

  defp assert_done(context, title, message) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(children(todos, context.parent.uuid), fn todo ->
               todo.title == title and todo.status == "done"
             end)
           end),
           message <>
             "; done: " <>
             inspect(
               for todo <- children(AppReset.todos(), context.parent.uuid),
                   todo.status == "done",
                   do: todo.title
             )
  end

  defp children(todos, parent_uuid) do
    Enum.filter(todos.all, fn todo ->
      Enum.any?(todo.links || [], &(&1.uuid == parent_uuid))
    end)
  end

  # As spex 29: the details pane is the right half of the content area, the
  # section's rows start at `pane_height - 330 + 10`, 26px apart, and the
  # 14px checkbox sits at the section's left pad. Checkboxes, not titles: a
  # title opens the child, and the list then scrolls to it.
  defp click_check(index) do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    pane_height = h - 108 - 26
    top = pane_height - 330 + 10
    Probes.click(w / 2 + 24 + 7, 108 + top + index * 26 + 13)
    Process.sleep(300)
  end

  # The pager line under the four rows reads back, then forward: "N
  # earlier" is a 100px strip 16px right of the checkbox, "+ N more" 120px
  # further (QA B-108: forward came first). By geometry, as `click_element`
  # reports details-pane bounds in pane-local coordinates.
  defp click_pager(which) do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    pane_height = h - 108 - 26
    top = pane_height - 330
    dx = if which == :more, do: 186, else: 66
    Probes.click(w / 2 + 24 + dx, 108 + top + 125)
    Process.sleep(600)
  end

  # As spex 33: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
