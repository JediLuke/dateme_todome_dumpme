defmodule TodoMe.DialogPasteOneLineSpex do
  @moduledoc """
  Two lines pasted into the New TODO dialog's one-line fields (Title, Tags)
  become one line in the field, as they already do in the details pane's
  subtask field (B-254) and "make subtask of…" (B-197).

  From QA B-257 (shift 20261016-005001): the dialog's one-line fields kept
  the line break and drew both lines over each other at the same place
  until Create, which stored them joined.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Two lines pasted into the dialog's one-line fields read as one",
    description: "Title and Tags show the pasted lines joined by a space",
    tags: [:new_todo, :tags, :clipboard] do
    scenario "two lines pasted with Ctrl+V into Title, then into Tags" do
      given_ "New TODO is open and the clipboard holds two lines", context do
        clipboard = ScenicWidgets.Clipboard.adapter()
        previous = clipboard.paste()
        copy!(clipboard, "first line\nsecond line")
        AppReset.reset_view!()
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(300)
        {:ok, Map.merge(context, %{previous: previous, clipboard: clipboard})}
      end

      when_ "they are pasted into Title with Ctrl+V", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "Title shows one line", context do
        assert AppReset.wait_for_text_matching?(~r/^first line second line$/),
               "Title does not show the pasted lines as one: \"first line second line\""

        {:ok, context}
      end

      when_ "two more lines are pasted into Tags", context do
        copy!(context.clipboard, "tag one\ntag two")
        AppReset.click_element_at!(:tag_field)
        Process.sleep(300)
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "Tags shows one line", context do
        assert AppReset.wait_for_text_matching?(~r/^tag one tag two$/),
               "Tags does not show the pasted lines as one: \"tag one tag two\""

        Keyboard.chord(:key_esc)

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
