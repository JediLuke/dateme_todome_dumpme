defmodule TodoMe.SubtaskDraftSpex do
  @moduledoc """
  A half-typed subtask belongs to the TODO it was typed under: opening
  another TODO is refused while the field holds it, and once it is cleared
  the next TODO starts with an empty subtask field.

  From QA B-044 (shift 20261013-130001): the field kept its text across a
  change of TODO, so Enter on the next one filed the old draft under the
  wrong parent. Since QA B-123 (Q-031: "a half-typed subtask counts as
  unsaved too") the switch itself waits for the field to be emptied.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @refused "Unable to switch TODO: editing in progress"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Subtask draft", description: "stays with its TODO", tags: [:details, :subtasks] do
    scenario "a draft left in the field, then another TODO opened" do
      when_ "a subtask is half typed under one TODO and another is opened", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("half typed")
        Process.sleep(300)

        other = AppReset.todo!("Water the plants")
        AppReset.click_todo!(other.title)
        Process.sleep(600)
        {:ok, Map.merge(context, %{other: other, first: AppReset.todo!("Old idea")})}
      end

      then_ "the switch is refused while the field holds the draft", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: @refused}, view.status_message)
               end)

        assert AppReset.view().selected_uuid == context.first.uuid
        assert AppReset.todos().cursor == context.first.uuid
        {:ok, context}
      end

      when_ "typing goes on, the draft is filed where it was typed, and the other TODO clicked again",
            context do
        # The refused press blurred the field; the refusal hands it back, so
        # no click into it first (QA B-168).
        Keyboard.type(" more")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(600)
        AppReset.click_todo!(context.other.title)

        assert AppReset.wait_for_view(fn view ->
                 view.selected_uuid == context.other.uuid
               end)

        Process.sleep(400)
        {:ok, context}
      end

      when_ "a subtask is typed and entered on the second TODO", context do
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("fresh")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "exactly what was typed there is filed under it", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "fresh" and
                     Enum.any?(todo.links || [], &(&1.uuid == context.other.uuid))
                 end)
               end),
               "no subtask titled exactly \"fresh\"; children: " <>
                 inspect(
                   for todo <- AppReset.todos().all,
                       Enum.any?(todo.links || [], &(&1.uuid == context.other.uuid)),
                       do: todo.title
                 )

        half = Enum.filter(AppReset.todos().all, &String.contains?(&1.title || "", "half"))
        assert [%{title: "half typed more", links: links}] = half
        assert Enum.any?(links || [], &(&1.uuid == context.first.uuid))
        refute Enum.any?(links || [], &(&1.uuid == context.other.uuid))
        {:ok, context}
      end
    end
  end

  # As spex 33: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
