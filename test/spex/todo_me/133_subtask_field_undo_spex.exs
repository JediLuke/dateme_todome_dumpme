defmodule TodoMe.SubtaskFieldUndoSpex do
  @moduledoc """
  Ctrl+Z undoes typing in the details pane's subtask fields.

  From QA B-228: the editor and the search bar undo (B-160 routes the chord
  to the field, which binds it only when `:store_backed`), but the pane
  listened to the keyboard only while editing, so in "+ add a subtask…" and
  "↳ make subtask of…" Ctrl+Z did nothing. Each field is typed into, undone
  and Entered here, and the store says what the field held.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Subtask field undo",
    description: "Ctrl+Z in the pane's subtask fields takes back the last typing",
    tags: [:details, :subtasks, :edit] do
    scenario "Ctrl+Z in + add a subtask… before Enter" do
      given_ "Old idea's pane open", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Spex 133 stepX is typed, Ctrl+Z pressed, then Enter", context do
        AppReset.focus_point!(field_point(:subtask_field))
        Process.sleep(300)
        Keyboard.type("Spex 133 stepX")
        Process.sleep(300)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask made is the undone text", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Spex 133 step"))
               end),
               "no subtask \"Spex 133 step\": " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        refute Enum.any?(AppReset.todos().all, &(&1.title == "Spex 133 stepX"))
        {:ok, context}
      end
    end

    scenario "Ctrl+Z in ↳ make subtask of… before Enter" do
      given_ "Old idea's pane open", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Payx (no match) is typed, Ctrl+Z pressed, then Enter", context do
        AppReset.focus_point!(field_point(:parent_pick_field))
        Process.sleep(300)
        Keyboard.type("Payx")
        Process.sleep(400)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "Old idea moved under the first match for Pay", context do
        assert AppReset.wait_for_text?(~s(Moved "Old idea" under "Pay the electricity bill")),
               "no move: Ctrl+Z did not take the x back"

        {:ok, context}
      end
    end
  end

  # As spex 100: a field's registered origin is pane-local until the pane
  # has been placed once. The upper half of the field (B-220).
  defp field_point(id) do
    {x, y} = AppReset.element_origin!(id)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 8}
  end
end
