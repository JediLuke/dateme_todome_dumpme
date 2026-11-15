defmodule TodoMe.LinkPickerArrowsSpex do
  @moduledoc """
  Down and Up walk the details editor's `[[` picker, and Enter picks the
  row they lit, not always the first. The description's caret stays at the
  end of the `[[query` while they do, so the link lands where the query was
  and typing goes on just after it.

  From QA B-075's leftover (keyboard, low per U-009). `[[pla` offers two
  TODOs in the fixture: "Water the plants", then "Plan the cobalt
  expedition". Typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  @original "no priority, needs triage"
  @water "Water the plants"
  @cobalt "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # The source open in the editor, the keyboard in its description.
  defp edit_description!(caret_key) do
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
    Keyboard.chord(caret_key)
    Process.sleep(200)
    uuid
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  defp link(title), do: "[#{title}](memex://#{AppReset.todo!(title).uuid})"

  spex "Down and Up in the [[ link picker",
    description: "Enter picks the row Down lit, and the caret stays at the query",
    tags: [:links, :edit, :keyboard] do
    scenario "Down lights the second row, and Enter links it at the caret" do
      given_ "the source's description is being edited, the caret at its start", context do
        {:ok, Map.put(context, :uuid, edit_description!(:key_home))}
      end

      when_ "[[pla is typed, Down pressed and then Enter", context do
        Keyboard.type("[[pla")
        assert AppReset.wait_for_text?("Link to — click"), "[[pla listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        {:ok, context}
      end

      and_ "typing goes on, and Ctrl+S saves", context do
        Keyboard.type("Z ")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the second row is linked where [[pla was, and the typing after it", context do
        expected = "#{link(@cobalt)}Z #{@original}"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        {:ok, context}
      end
    end

    scenario "Down stops at the last row, Up walks back to the first" do
      given_ "the source's description is being edited, the caret at its end", context do
        {:ok, Map.put(context, :uuid, edit_description!(:key_end))}
      end

      when_ "[[pla is typed, Down pressed three times, Up twice, then Enter", context do
        Keyboard.type(" see [[pla")
        assert AppReset.wait_for_text?("Link to — click"), "[[pla listed no TODOs"
        Process.sleep(300)

        for key <- [:key_down, :key_down, :key_down, :key_up, :key_up] do
          Keyboard.chord(key)
          Process.sleep(150)
        end

        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the first row is linked, with no newline and nothing else moved", context do
        expected = "#{@original} see #{link(@water)} X"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
