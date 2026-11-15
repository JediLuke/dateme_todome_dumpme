defmodule TodoMe.SwitchGuardSpex do
  @moduledoc """
  Opening another TODO while the editor holds unsaved changes is refused,
  with a status line, instead of throwing the typed text away.

  From QA B-123 (shift 20261014-073001): one click on another list row
  opened that TODO and silently dropped the title and description edits.
  The user's answer (Q-031): "Block the switch but have a little status line
  … saying 'Unable to switch TODO, editing in progress'". An editor opened
  and left untouched loses nothing, so it lets the switch go ahead.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @refused "Unable to switch TODO: editing in progress"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    # The rows of the run before have the same titles: let the list redraw
    # the reseeded ones before the first click, or it opens a stale uuid.
    Process.sleep(1_500)
    :ok
  end

  spex "the switch guard",
    description: "a row click mid-edit keeps the editor and its text",
    tags: [:edit, :details, :list, :draft] do
    scenario "a row click with a typed title is refused, then allowed after Save" do
      when_ "a title edit is typed and another row clicked", context do
        todo = AppReset.todo!("Water the plants")
        start_edit!(todo.title)
        Keyboard.chord(:key_end)
        Keyboard.type(" XYZ")
        Process.sleep(400)
        AppReset.click_todo!("Old idea")
        Process.sleep(600)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the same TODO stays open in the editor, with the status line", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: @refused}, view.status_message)
               end)

        view = AppReset.view()
        assert view.selected_uuid == context.uuid
        assert view.editing?
        {:ok, context}
      end

      then_ "the cursor did not move and nothing was written", context do
        todos = AppReset.todos()
        assert todos.cursor == context.uuid
        assert Enum.find(todos.all, &(&1.uuid == context.uuid)).title == "Water the plants"
        {:ok, context}
      end

      when_ "typing goes on after the refusal", context do
        # The press blurred the title; the refusal hands it back (QA B-168).
        Keyboard.type(" Q")
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the row of the TODO being edited is clicked", context do
        AppReset.click_todo!("Water the plants")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the editor stays open on it", context do
        view = AppReset.view()
        assert view.selected_uuid == context.uuid
        assert view.editing?, "reopening the TODO being edited closed the editor"
        {:ok, context}
      end

      when_ "Ctrl+S is pressed", context do
        # Both presses blurred the title, and both handed it back: the
        # keyboard saves, as it would have before them (QA B-168).
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end

      then_ "storage holds the edit, typing after the refusal included", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title ==
                   "Water the plants XYZ Q"
               end)

        {:ok, context}
      end

      when_ "another row is clicked after the save", context do
        Process.sleep(400)
        AppReset.click_todo!("Old idea")
        {:ok, context}
      end

      then_ "it opens", context do
        other = AppReset.todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == other.uuid end)
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == other.uuid end)
        {:ok, context}
      end
    end

    scenario "an editor opened and left untouched lets the switch go ahead" do
      when_ "the editor is opened, nothing typed, and another row clicked", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(1_000)
        start_edit!("Write TodoMe spex")
        AppReset.click_todo!("Old idea")
        {:ok, context}
      end

      then_ "the other TODO opens in the viewer, with no refusal", context do
        other = AppReset.todo!("Old idea")

        assert AppReset.wait_for_view(fn view ->
                 view.selected_uuid == other.uuid and not view.editing?
               end)

        refute match?(%{text: @refused}, AppReset.view().status_message)
        {:ok, context}
      end
    end
  end

  defp start_edit!(title) do
    # Right after the reseed the row may not be drawn yet.
    assert AppReset.wait_for_text?(title)
    AppReset.click_todo!(title)
    todo = AppReset.todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
    Process.sleep(400)
    Keyboard.type("e")
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(600)
  end
end
