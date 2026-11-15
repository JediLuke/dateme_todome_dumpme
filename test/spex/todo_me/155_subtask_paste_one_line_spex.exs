defmodule TodoMe.SubtaskPasteOneLineSpex do
  @moduledoc """
  Two lines pasted into the details pane's "+ add a subtask…" field become
  one line in the field, as they already do in "make subtask of…" (B-197).

  From QA B-254: the one-line field kept the line break and drew both lines
  over each other at the same place ("first line" on "second line") until
  Enter, which stored them joined.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @todo "Old idea"
  @two_lines "first line\nsecond line"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Two lines pasted into the subtask field read as one",
    description: "the field shows the pasted lines joined by a space",
    tags: [:subtasks, :details, :clipboard] do
    scenario "two lines pasted with Ctrl+V" do
      given_ "a TODO open in the pane and the clipboard holding two lines", context do
        clipboard = ScenicWidgets.Clipboard.adapter()
        previous = clipboard.paste()
        :ok = clipboard.copy(@two_lines)

        assert Enum.any?(1..40, fn _ ->
                 clipboard.paste() == {:ok, @two_lines} or (Process.sleep(50) && false)
               end),
               "the clipboard never held the two lines"

        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@todo)
        Process.sleep(300)
        AppReset.click_todo!(@todo)
        uuid = AppReset.todo!(@todo).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        AppReset.click_element_at!(:subtask_field)
        Process.sleep(300)
        {:ok, Map.merge(context, %{previous: previous, clipboard: clipboard})}
      end

      when_ "they are pasted with Ctrl+V", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the field shows one line", context do
        assert AppReset.wait_for_text_matching?(~r/^first line second line$/),
               "the field does not show the pasted lines as one: \"first line second line\""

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
end
