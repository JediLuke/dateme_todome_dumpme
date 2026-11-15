defmodule TodoMe.LinkPickerSpex do
  @moduledoc """
  The details editor's `[[` picker: typing `[[` in the description lists the
  TODOs it could link (three letters first) under the Tags field, and a press
  on one replaces the `[[query` with `[Title](memex://<uuid>)` and leaves the
  caret just after it, so typing goes on there, at the end of the text or in
  the middle. Saving keeps the link exactly.

  From QA B-075 piece 3 (INBOX U-007), built once Q-026's contrib bump gave
  direct-mode fields `set_cursor`. Typed with real key presses; the row is
  picked by mouse, as the user works.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  @original "no priority, needs triage"
  @tap "Fix the leaking tap"
  @cobalt "Plan the cobalt expedition"
  @spex "Write TodoMe spex"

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

  spex "The [[ link picker",
    description: "a TODO picked from the description's [[ list is linked by uuid",
    tags: [:links, :edit] do
    scenario "a pick at the end of the text, then more typing and Ctrl+S" do
      given_ "the source's description is being edited, the caret at its end", context do
        {:ok, Map.merge(context, %{uuid: edit_description!(:key_end), tap: AppReset.todo!(@tap)})}
      end

      when_ "[[ is typed", context do
        Keyboard.type(" see [[")
        {:ok, context}
      end

      then_ "the picker asks for three letters and offers nothing yet", context do
        assert AppReset.wait_for_text?("Link a TODO: type 3+ letters of its title"),
               "[[ opened no link picker"

        # By its heading, not `:link_pick_0`'s bounds: a row another spex drew
        # keeps its registered bounds after it is gone (QA B-209).
        refute AppReset.wait_for_text?("Link to — click", 300)
        {:ok, context}
      end

      when_ "the query is typed and the first row pressed", context do
        Keyboard.type("lea")
        assert AppReset.wait_for_text?("Link to — click"), "[[lea listed no TODOs"
        Process.sleep(300)
        AppReset.click_element_at!(:link_pick_0)
        Process.sleep(500)
        {:ok, context}
      end

      and_ "typing goes on, and Ctrl+S saves", context do
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the link where [[lea was, and the typing after it", context do
        expected = "#{@original} see [#{@tap}](memex://#{context.tap.uuid}) X"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        refute AppReset.view().editing?, "Ctrl+S left the editor open"
        {:ok, context}
      end
    end

    scenario "a pick in the middle of the text keeps the caret after the link" do
      given_ "the source's description is being edited, the caret at its start", context do
        {:ok,
         Map.merge(context, %{uuid: edit_description!(:key_home), cobalt: AppReset.todo!(@cobalt)})}
      end

      when_ "[[cobalt is typed and its row pressed", context do
        Keyboard.type("[[cobalt")
        assert AppReset.wait_for_text?("Link to — click"), "[[cobalt listed no TODOs"
        Process.sleep(300)
        AppReset.click_element_at!(:link_pick_0)
        Process.sleep(500)
        {:ok, context}
      end

      and_ "typing goes on, and Ctrl+S saves", context do
        Keyboard.type("Z ")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the typing landed just after the link, before the old text", context do
        expected = "[#{@cobalt}](memex://#{context.cobalt.uuid})Z #{@original}"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        {:ok, context}
      end
    end

    scenario "Esc closes only the picker; typing opens it again, and Enter picks" do
      given_ "the source's description is being edited, the caret at its end", context do
        {:ok,
         Map.merge(context, %{
           uuid: edit_description!(:key_end),
           plants: AppReset.todo!("Water the plants")
         })}
      end

      when_ "[[wat is typed and Esc pressed", context do
        Keyboard.type(" [[wat")
        assert AppReset.wait_for_text?("Link to — click"), "[[wat listed no TODOs"
        Keyboard.chord(:key_esc)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the picker is gone, the editor is still open, and nothing was typed away",
            context do
        refute ScenicMcp.Query.text_visible?("Link to — click"), "Esc left the picker open"
        assert AppReset.view().editing?, "Esc closed the editor, not just the picker"
        {:ok, context}
      end

      when_ "the query goes on and Enter is pressed", context do
        Keyboard.type("er")
        assert AppReset.wait_for_text?("Link to — click"), "typing did not reopen the picker"
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(500)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the link replaced [[water, with no newline, and the target is mentioned",
            context do
        expected = "#{@original} [Water the plants](memex://#{context.plants.uuid})"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        assert AppReset.wait_for_todos(fn _todos ->
                 Enum.any?(
                   stored(context.plants.uuid).backlinks || [],
                   &(&1.kind == "mentions" and &1.uuid == context.uuid)
                 )
               end),
               "the target has no mention from the source"

        {:ok, context}
      end
    end

    scenario "[[ typed inside a link's own text is text, not a new link (B-199)" do
      given_ "the source's description ends in a picked link", context do
        uuid = edit_description!(:key_end)
        Keyboard.type(" see [[cobalt")
        assert AppReset.wait_for_text?("Link to — click"), "[[cobalt listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(500)

        {:ok,
         Map.merge(context, %{
           uuid: uuid,
           cobalt: AppReset.todo!(@cobalt),
           spex: AppReset.todo!(@spex)
         })}
      end

      when_ "the caret steps back into the link's text and [[spe + Enter is typed", context do
        # Back over `](memex://<uuid>)`: 10 + 36 + 1 graphemes.
        for _ <- 1..47, do: Keyboard.chord(:key_left)
        Process.sleep(200)
        Keyboard.type("[[spe")
        Process.sleep(600)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the old link is whole, and nothing links the TODO the picker would have offered",
            context do
        assert AppReset.wait_for_todos(fn _todos -> not AppReset.view().editing? end),
               "Ctrl+S left the editor open"

        data = stored(context.uuid).data

        refute data =~ context.spex.uuid,
               "a pick inside the link's text nested a link in it: #{inspect(data)}"

        assert String.ends_with?(data, "[[spe\n](memex://#{context.cobalt.uuid})"),
               "the cobalt link was not kept whole: #{inspect(data)}"

        {:ok, context}
      end
    end

    scenario "Tab out of the description closes the picker; its rows can't link from Tags (B-200)" do
      given_ "the source's description is being edited, the caret at its end", context do
        {:ok, Map.put(context, :uuid, edit_description!(:key_end))}
      end

      when_ "[[cobalt lists a TODO and Tab moves to the Tags field", context do
        Keyboard.type(" see [[cobalt")
        assert AppReset.wait_for_text?("Link to — click"), "[[cobalt listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(600)
        {:ok, context}
      end

      and_ "the place the picker's row was is pressed, and Save", context do
        # Gone with the box, the row can't be pressed; a stale id still is.
        # Save by mouse: a press outside Tags leaves no field the keyboard
        # (B-125, B-201).
        _ = ScenicMcp.Tools.click_element(%{"element_id" => "link_pick_0"})
        Process.sleep(500)
        AppReset.click_element_at!(:save_todo)
        {:ok, context}
      end

      then_ "the description keeps its [[cobalt as typed, with no link", context do
        expected = "#{@original} see [[cobalt"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
