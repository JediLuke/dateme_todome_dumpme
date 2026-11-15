defmodule TodoMe.InvisibleTitleSpex do
  @moduledoc """
  A title of nothing but a zero-width space is blank.

  From QA B-226: `String.trim/1` strips whitespace but keeps format
  characters (U+200B, U+200F, U+FEFF), so a lone zero-width space pasted
  from a web page passed "Title is required" and made a TODO drawn as a
  tofu box. The New TODO dialog, the details editor's title and the pane's
  subtask field each take the paste here, and the store is asserted.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @zwsp "​"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    clipboard = ScenicWidgets.Clipboard.adapter()
    previous = clipboard.paste()

    on_exit(fn ->
      case previous do
        {:ok, text} -> clipboard.copy(text)
        _nothing -> :ok
      end
    end)

    :ok
  end

  # As spex 56: wait until the clipboard really holds the text.
  defp copy!(text) do
    clipboard = ScenicWidgets.Clipboard.adapter()
    :ok = clipboard.copy(text)

    assert Enum.any?(1..40, fn _ ->
             clipboard.paste() == {:ok, text} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(text)}"
  end

  defp invisible_titles do
    AppReset.todos().all
    |> Enum.map(& &1.title)
    |> Enum.filter(&(String.trim(&1) == "" or String.contains?(&1, @zwsp)))
  end

  spex "Invisible titles",
    description: "a pasted zero-width space alone is refused as a title",
    tags: [:clipboard, :validation] do
    scenario "the New TODO dialog refuses it" do
      given_ "the dialog open, and a zero-width space on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!(@zwsp)
        {:ok, Map.put(context, :count, length(AppReset.todos().all))}
      end

      when_ "it is pasted as the title and Create pressed", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Probes.click_element("create_todo")
        Process.sleep(800)
        {:ok, context}
      end

      then_ "nothing is created, and the dialog stays open saying why", context do
        assert invisible_titles() == []
        assert length(AppReset.todos().all) == context.count
        assert AppReset.view().dialog == :new_todo
        assert AppReset.wait_for_text?("Title is required")
        {:ok, context}
      end
    end

    scenario "the details editor keeps the old title" do
      given_ "a TODO open in the editor, a zero-width space on the clipboard", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(500)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?)
        Process.sleep(600)
        copy!(@zwsp)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the whole title is replaced by the paste and Save pressed", context do
        Keyboard.chord(:key_a, [:ctrl])
        Process.sleep(200)
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Probes.click_element("save_todo")
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the title is unchanged and the editor is still open", context do
        assert AppReset.todo!("Old idea").uuid == context.uuid
        assert invisible_titles() == []
        assert AppReset.view().editing?, "Save closed the editor on an invisible title"
        Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end

    scenario "the subtask field makes no subtask" do
      given_ "a TODO's pane open, a zero-width space on the clipboard", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Water the plants")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(400)
        copy!(@zwsp)
        {:ok, Map.put(context, :count, length(AppReset.todos().all))}
      end

      when_ "it is pasted into the subtask field and Enter pressed", context do
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "no TODO is added", context do
        assert invisible_titles() == []
        assert length(AppReset.todos().all) == context.count
        {:ok, context}
      end
    end
  end

  # As spex 100: the field's registered origin is pane-local until the pane
  # has been placed once.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 8}
  end
end
