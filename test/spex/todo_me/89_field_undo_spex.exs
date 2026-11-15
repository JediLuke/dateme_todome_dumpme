defmodule TodoMe.FieldUndoSpex do
  @moduledoc """
  Ctrl+Z and Ctrl+Shift+Z in the details editor and the search bar.

  From QA B-160 (shift 20261014-172001): Ctrl+Z did nothing in any text
  field. The TextField keeps an undo stack in `:direct` mode but binds the
  keys only in `:store_backed` mode, so Ctrl+A and a stray keystroke wiped a
  title with no way back but cancelling the whole edit.

  Each Ctrl+Z is one step: a second binding (the field's own, after a
  contrib bump) would undo two, and the search scenario would see it.
  The New TODO dialog is left out on purpose: its fields outlive a draft
  and keep their undo history, so Ctrl+Z in a fresh dialog brought back
  the last one's text (B-160).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "Ctrl+Z undoes and Ctrl+Shift+Z redoes in the text fields",
    description: "one step per press, in the details editor and the search bar",
    tags: [:edit, :details, :search, :keyboard] do
    scenario "Ctrl+A and a stray key over a title, then Ctrl+Z" do
      when_ "the editor's title is selected, overtyped, undone and extended", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Pay the electricity bill")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("X")
        Process.sleep(200)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(200)
        Keyboard.type(" soon")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the saved title is the old one, extended", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn _ -> created("Pay the electricity bill soon") end),
               "Ctrl+Z did not bring the title back: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        {:ok, context}
      end
    end

    scenario "undo and redo in the search bar reach the search" do
      when_ "cobalt is searched and the last letter undone", context do
        AppReset.reset_view!()
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        Process.sleep(300)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end)
        Keyboard.chord(:key_z, [:ctrl])
        {:ok, context}
      end

      then_ "the search is one letter shorter, and Ctrl+Shift+Z puts it back", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobal" end),
               "Ctrl+Z in the search bar: the search is " <> inspect(AppReset.todos().search)

        Keyboard.chord(:key_z, [:ctrl, :shift])

        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end),
               "Ctrl+Shift+Z in the search bar: the search is " <>
                 inspect(AppReset.todos().search)

        Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end
  end
end
