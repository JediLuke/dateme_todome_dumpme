defmodule TodoMe.PaneFollowsCursorSpex do
  @moduledoc """
  With the details pane open, moving the cursor opens the TODO it lands on,
  so the highlighted row and the pane never show different TODOs. While the
  pane holds unsaved text, the move is refused with the status line instead.

  From QA Q-033 (shift 20261014-154001): click a row, then `j j`, and the
  list highlighted one TODO while the pane showed another; space completed
  the highlighted one and `x` asked about the open one. The user's answer:
  "If the todo details pane has something in the text inputs, then the
  keyboard shortcuts should do nothing. Otherwise honor them (and swap the
  todo details)".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @refused "Unable to switch TODO: editing in progress"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    Process.sleep(1_500)
    :ok
  end

  spex "the pane follows the cursor",
    description: "j/k with the pane open swap the pane, unless it holds unsaved text",
    tags: [:list, :details, :keyboard] do
    scenario "j and k with the pane open" do
      when_ "a row is clicked open and j pressed twice", context do
        open!("Cancelled thing")
        Keyboard.type("j")
        Process.sleep(300)
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the pane shows the TODO two rows down, and the cursor is on it", context do
        target = row_after("Cancelled thing", 2)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == target end)
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == target end)
        {:ok, Map.put(context, :target, target)}
      end

      when_ "k is pressed", context do
        Process.sleep(300)
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the pane steps back with the cursor", context do
        target = row_after("Cancelled thing", 1)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == target end)
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == target end)
        {:ok, Map.put(context, :target, target)}
      end

      when_ "space is pressed", context do
        Process.sleep(300)
        Keyboard.type(" ")
        {:ok, context}
      end

      then_ "it completes the TODO the pane shows", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.target)).status == "done"
               end)

        {:ok, context}
      end
    end

    scenario "j with a half-typed subtask in the pane" do
      when_ "a subtask is half typed, Esc gives the list the keyboard, and j is pressed",
            context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(1_000)
        todo = open!("Old idea")
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("half")
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.focus == :list end)
        Keyboard.type("j")
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the move is refused: status line, same TODO, cursor unmoved", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: @refused}, view.status_message)
               end)

        assert AppReset.view().selected_uuid == context.uuid
        assert AppReset.todos().cursor == context.uuid
        {:ok, context}
      end

      when_ "the list gets the keyboard again and space is pressed", context do
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.focus == :list end)
        Keyboard.type(" ")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "nothing is completed", context do
        assert Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).status != "done"
        {:ok, context}
      end

      when_ "the draft is entered", context do
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "it is filed under the TODO it was typed in, as typed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "half" and
                     Enum.any?(todo.links || [], &(&1.uuid == context.uuid))
                 end)
               end)

        {:ok, context}
      end
    end
  end

  defp open!(title) do
    assert AppReset.wait_for_text?(title)
    AppReset.click_todo!(title)
    todo = AppReset.todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
    assert AppReset.wait_for_todos(fn todos -> todos.cursor == todo.uuid end)
    Process.sleep(400)
    todo
  end

  # The uuid `steps` rows below `title` in the list as shown.
  defp row_after(title, steps) do
    visible = AppReset.todos().visible
    index = Enum.find_index(visible, &(&1.title == title))
    Enum.at(visible, index + steps).uuid
  end

  # As spex 45: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
