defmodule TodoMe.ResizeKeepsEditorTypingSpex do
  @moduledoc """
  A window resize in the middle of an edit keeps what the editor's fields
  hold: the typed text stays on screen, the field keeps the keyboard and
  its caret, and the next keys add to the typing.

  From QA B-203 (shift 20261015-095001): a new pane size re-inited the
  title, description and Tags fields from the texts the editor opened
  with, unfocused, so the typing vanished from the screen and the next
  keystroke went nowhere or replaced the draft. Typed with real key
  presses; the TODO is opened and the description pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  defp open_editor!(title) do
    AppReset.reset_view!()
    todo = AppReset.todo!(title)
    AppReset.click_todo!(todo.title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
    Process.sleep(600)
    Keyboard.type("e")
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(400)
    todo
  end

  spex "A resize keeps the details editor's typing",
    description: "the fields keep their text, caret and keyboard through a new window size",
    tags: [:details, :editor, :resize] do
    scenario "the title, typed into before a resize, takes more typing after it" do
      when_ "the title is typed into, the window resized, and typing goes on", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        todo = open_editor!("Read Widgex guide")
        Keyboard.type(" one")
        Process.sleep(300)
        ViewportResizer.resize(1100, 720)
        Process.sleep(1_200)
        {:ok, Map.put(context, :todo, todo)}
      end

      then_ "the title field still shows the typing", context do
        assert AppReset.wait_for_text_matching?(~r/^Read Widgex guide one$/),
               "after the resize the title field no longer shows \"Read Widgex guide one\""

        {:ok, context}
      end

      then_ "the next keys add to it, and Ctrl+S saves both halves", context do
        Keyboard.type(" two")
        Process.sleep(300)
        assert AppReset.view().editing?, "the typing after the resize left the editor"
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.todo.uuid).title == "Read Widgex guide one two"
               end),
               "title is " <> inspect(stored(context.todo.uuid).title)

        {:ok, context}
      end
    end

    scenario "the description keeps its caret and keyboard through a resize" do
      when_ "the description is typed into, the window resized back, and typing goes on",
            context do
        ViewportResizer.resize(1100, 720)
        Process.sleep(900)
        todo = open_editor!("Old idea")
        AppReset.click_element_at!(:description_editor)
        Process.sleep(400)
        # One line: Home puts the caret at its start, wherever the press did.
        Keyboard.chord(:key_home)
        Keyboard.type("aa ")
        Process.sleep(300)
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_200)
        Keyboard.type("bb ")
        Process.sleep(300)
        {:ok, Map.put(context, :todo, todo)}
      end

      then_ "Ctrl+S saves both halves where the caret was", context do
        assert AppReset.view().editing?, "the typing after the resize left the editor"
        Keyboard.chord(:key_s, [:ctrl])
        expected = "aa bb " <> (context.todo.data || "")

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.todo.uuid).data == expected
               end),
               "description is #{inspect(stored(context.todo.uuid).data)}, " <>
                 "expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
