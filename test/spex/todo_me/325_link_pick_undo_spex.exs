defmodule TodoMe.LinkPickUndoSpex do
  @moduledoc """
  Ctrl+Z after a `[[` link picked **by mouse** goes back to the query as it
  was typed, whole, and Ctrl+Shift+Z brings the link back.

  The pane puts the linked text into the field, and contrib's text put keeps
  no undo step, so the query's last state was never on the stack: Ctrl+Z
  went to the state before its last letter (`[[cobal`, not `[[cobalt`), and
  a letter the user typed was gone. An Enter pick was right, as the newline
  it types is an undo step (QA B-453, shift 20261019-064001).

  Typed with real key presses; the row is pressed with the mouse.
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

  # The source open in the editor, the caret at the end of its description.
  defp edit_description! do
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
    uuid
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  # `[[cobalt` typed and its row pressed: the link is in the field.
  defp pick_by_mouse! do
    Keyboard.type(" see [[cobalt")
    assert AppReset.wait_for_text?("Link to — click"), "[[cobalt listed no TODOs"
    Process.sleep(300)
    AppReset.click_element_at!(:link_pick_0)
    Process.sleep(500)
  end

  defp save_and_expect!(uuid, expected) do
    Keyboard.chord(:key_s, [:ctrl])

    if not AppReset.wait_for_todos(fn _todos -> stored(uuid).data == expected end) do
      flunk("stored #{inspect(stored(uuid).data)}, expected #{inspect(expected)}")
    end
  end

  spex "Undo after a link picked by mouse",
    description: "Ctrl+Z gives back the whole [[query, Ctrl+Shift+Z the link",
    tags: [:links, :edit, :undo] do
    scenario "Ctrl+Z after the pick, then Ctrl+S" do
      given_ "a link to cobalt was picked by mouse", context do
        uuid = edit_description!()
        pick_by_mouse!()
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Ctrl+Z is pressed once and the edit saved", context do
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(400)
        {:ok, context}
      end

      then_ "storage holds the query as typed, every letter of it", context do
        save_and_expect!(context.uuid, "#{@original} see [[cobalt")
        {:ok, context}
      end
    end

    scenario "Ctrl+Z, then Ctrl+Shift+Z, then Ctrl+S" do
      given_ "a link to cobalt was picked by mouse", context do
        uuid = edit_description!()
        pick_by_mouse!()
        {:ok, Map.merge(context, %{uuid: uuid, cobalt: AppReset.todo!(@cobalt)})}
      end

      when_ "Ctrl+Z, then Ctrl+Shift+Z, are pressed and the edit saved", context do
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(400)
        Keyboard.chord(:key_z, [:ctrl, :shift])
        Process.sleep(400)
        {:ok, context}
      end

      then_ "storage holds the link again", context do
        save_and_expect!(
          context.uuid,
          "#{@original} see [#{@cobalt}](memex://#{context.cobalt.uuid})"
        )

        {:ok, context}
      end
    end
  end
end
