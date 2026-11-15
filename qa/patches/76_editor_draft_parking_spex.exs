defmodule TodoMe.EditorDraftParkingSpex do
  @moduledoc """
  Opening another TODO mid-edit parks the editor's draft instead of losing it.

  From QA B-123 (shift 20261014-073001): with the details editor open and
  text typed, one click on another list row opened that TODO and silently
  threw the title and description edits away. Every other way out of the
  editor kept them. Q-031 option 1: the pane parks the draft under the TODO
  it was typed for, the status line says so, and `e` on that TODO picks it
  up again; Save writes it and Cancel drops it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    # The rows of the run before have the same titles: let the list redraw
    # the reseeded ones before the first click, or it opens a stale uuid.
    Process.sleep(1_500)
    :ok
  end

  spex "a draft outlives opening another TODO",
    description: "a row click mid-edit parks the draft; e brings it back",
    tags: [:edit, :details, :list, :draft] do
    scenario "parked by a row click, saved later" do
      when_ "a title edit is typed and another row clicked", context do
        todo = AppReset.todo!("Water the plants")
        start_edit!(todo.title)
        Keyboard.chord(:key_end)
        Keyboard.type(" XYZ")
        Process.sleep(300)
        AppReset.click_todo!("Old idea")
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the other TODO is open, nothing was written, and the status line says so",
            context do
        other = AppReset.todo!("Old idea")

        assert AppReset.wait_for_view(fn view ->
                 view.selected_uuid == other.uuid and not view.editing?
               end)

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: "Unsaved edit to " <> _}, view.status_message)
               end)

        assert Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title ==
                 "Water the plants"

        {:ok, context}
      end

      when_ "the first TODO is opened again, e pressed and Ctrl+S", context do
        start_edit!("Water the plants")
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the parked edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title ==
                   "Water the plants XYZ"
               end)

        {:ok, context}
      end
    end

    scenario "Cancel drops a picked-up draft for good" do
      when_ "a draft is parked, picked up again and cancelled", context do
        todo = AppReset.todo!("Write TodoMe spex")
        start_edit!(todo.title)
        Keyboard.chord(:key_end)
        Keyboard.type(" DROP")
        Process.sleep(300)
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != todo.uuid end)
        start_edit!(todo.title)
        AppReset.click_element_at!(:cancel_edit)
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the editor is opened once more and saved as it stands", context do
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end

      then_ "the cancelled text never reaches storage", context do
        Process.sleep(500)

        assert Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title ==
                 "Write TodoMe spex"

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
