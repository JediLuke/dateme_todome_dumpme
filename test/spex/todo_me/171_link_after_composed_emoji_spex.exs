defmodule TodoMe.LinkAfterComposedEmojiSpex do
  @moduledoc """
  The details editor's `[[` picker opens, and Enter links, on a line that
  holds an emoji made of two codepoints (a skin tone, a ZWJ sequence)
  typed from an emoji picker.

  From QA B-267 (shift 20261016-063001): the driver delivers 👍 and 🏽 as
  two codepoint events, and the TextField counts a column for each though
  they make one grapheme, so its caret ran one past the line's end and
  `[[cob` after the emoji opened no picker. Typed with real key presses and
  `Keyboard.compose/1`; the description is pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  @original "no priority, needs triage"
  @cobalt "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "[[ after a composed emoji",
    description: "an emoji typed as two codepoints leaves the [[ picker working",
    tags: [:links, :edit] do
    scenario "👍🏽 from an emoji picker, then [[cob and Enter" do
      given_ "the source's description is being edited, the caret at its end", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(300)
        Keyboard.chord(:key_end)
        Process.sleep(200)
        {:ok, Map.merge(context, %{uuid: uuid, cobalt: AppReset.todo!(@cobalt)})}
      end

      when_ "a two-codepoint emoji is composed, then [[cob typed", context do
        Keyboard.type(" ")
        Keyboard.compose("👍🏽")
        Keyboard.type(" [[cob")
        {:ok, context}
      end

      then_ "the picker lists the cobalt TODO, and Enter links it", context do
        assert AppReset.wait_for_text?("Link to — click"),
               "[[cob after the emoji opened no picker"

        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        expected = "#{@original} 👍🏽 [#{@cobalt}](memex://#{context.cobalt.uuid})"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, not #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
