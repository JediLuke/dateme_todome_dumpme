defmodule TodoMe.NewTagRowLongLabelSpex do
  @moduledoc """
  A press on "+ new tag …" adds the label as typed, however long (QA F-035,
  T-130).

  Once the typed label outgrew the band, the row's drawing stopped changing
  with each key ("…" at the same place, the width at the band's), and Scenic
  sends a scene's input list only when its drawing changes: the press then
  reached the dialog carrying the label from the first keystroke that
  overflowed, and stored it cut (58 of 63 characters at 1280×800). Done by
  presses at 1280×800; only the new TODO is written, with all its letters.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @long_tag "bbbbbbbbbbccccccccccddddddddddeeeeeeeeeeffffffffffgggggggggg123"
  @title "Long tag two"
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    size = ViewportResizer.viewport_size()
    AppReset.reset!()

    on_exit(fn ->
      {width, height} = size
      ViewportResizer.resize(width, height)
    end)

    :ok
  end

  defp others(todos) do
    todos.all
    |> Enum.reject(&(&1.title == @title))
    |> Enum.map(&{&1.uuid, &1.title, &1.tags, &1.data, &1.status})
    |> Enum.sort()
  end

  defp labels(todos) do
    case Enum.find(todos.all, &(&1.title == @title)) do
      %{tags: tags} ->
        Enum.reject(tags, &(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))

      nil ->
        nil
    end
  end

  spex "A long new tag is stored whole from its row",
    description: "\"+ new tag …\" cut with \"…\" still adds every typed letter",
    tags: [:tags, :create, :new_todo] do
    scenario "at 1280×800, New TODO" do
      given_ "a 1280×800 window, New TODO opened by its button, a title, Tags pressed",
             context do
        AppReset.reset!()
        ViewportResizer.resize(1280, 800)
        Process.sleep(800)
        before = others(AppReset.todos())

        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@title)
        Process.sleep(300)
        AppReset.focus_field!(:tag_field)
        Process.sleep(300)
        {:ok, Map.put(context, :before, before)}
      end

      when_ "a label too long for the band is typed", context do
        Keyboard.type(@long_tag)
        Process.sleep(600)

        assert AppReset.wait_for_text_matching?(~r/^\+ new tag .*…$/),
               "the long label drew no cut \"+ new tag …\" row"

        {:ok, context}
      end

      when_ "its \"+ new tag …\" row is pressed, then Create", context do
        AppReset.press_element!(:tag_new)
        Process.sleep(700)
        assert AppReset.view().dialog == :new_todo, "the press closed the dialog"
        AppReset.press_element!(:create_todo)
        {:ok, context}
      end

      then_ "the new TODO carries every typed letter, and no other TODO changed", context do
        assert AppReset.wait_for_todos(&(labels(&1) != nil)), "no TODO was created"

        assert AppReset.wait_for_todos(&(labels(&1) == [@long_tag])),
               "labels now: #{inspect(labels(AppReset.todos()))}, want [#{inspect(@long_tag)}]"

        assert others(AppReset.todos()) == context.before, "a TODO other than the new one changed"
        {:ok, context}
      end
    end
  end
end
