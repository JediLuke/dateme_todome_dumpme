defmodule TodoMe.EditorPasteOneLineSpex do
  @moduledoc """
  Two lines pasted into the details editor's one-line fields (title, Tags)
  become one line in the field, as they do in the New TODO dialog (B-257)
  and the pane's subtask field (B-254).

  From QA B-257 (shift 20261016-005001): the editor's Tags field kept the
  line break and drew both lines over each other at the same place.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @todo "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Two lines pasted into the editor's one-line fields read as one",
    description: "the title and Tags show the pasted lines joined by a space",
    tags: [:details, :editor, :clipboard] do
    scenario "two lines pasted with Ctrl+V into the title, then into Tags" do
      given_ "the editor is open and the clipboard holds two lines", context do
        clipboard = ScenicWidgets.Clipboard.adapter()
        previous = clipboard.paste()
        copy!(clipboard, "first line\nsecond line")
        AppReset.reset_view!()
        todo = AppReset.todo!(@todo)
        AppReset.click_todo!(@todo)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the TODO did not open"
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "the editor did not open"
        Process.sleep(400)
        {:ok, Map.merge(context, %{previous: previous, clipboard: clipboard})}
      end

      when_ "they are pasted into the title with Ctrl+V", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the title shows one line", context do
        assert AppReset.wait_for_text_matching?(~r/first line second line$/),
               "the title does not show the pasted lines as one"

        {:ok, context}
      end

      when_ "two more lines are pasted into Tags", context do
        copy!(context.clipboard, "tag one\ntag two")
        AppReset.click_element_at!(:tag_editor)
        Process.sleep(300)
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "Tags shows one line", context do
        assert AppReset.wait_for_text_matching?(~r/^tag one tag two$/),
               "Tags does not show the pasted lines as one: \"tag one tag two\""

        case context.previous do
          {:ok, text} -> context.clipboard.copy(text)
          _nothing -> :ok
        end

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  defp copy!(clipboard, text) do
    :ok = clipboard.copy(text)

    assert Enum.any?(1..40, fn _ ->
             clipboard.paste() == {:ok, text} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(text)}"
  end
end
