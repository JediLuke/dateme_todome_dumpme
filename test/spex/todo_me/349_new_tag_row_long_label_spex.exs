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
  The details editor has the same row (QA's 51-character repro at 960×640):
  its press is read by the pane, and Save keeps the TODO's other labels.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @long_tag "bbbbbbbbbbccccccccccddddddddddeeeeeeeeeeffffffffffgggggggggg123"
  @title "Long tag two"
  @markers ["#TODO", "TODO", "#todo", "todo"]
  @edited "Old idea"
  @editor_tag "hhhhhhhhhhiiiiiiiiiijjjjjjjjjjkkkkkkkkkkllllllllll5"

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

  defp tags_of(todos, title) do
    case Enum.find(todos.all, &(&1.title == title)) do
      %{tags: tags} -> tags
      nil -> nil
    end
  end

  # The editor's Tags field's window rect: its origin is pane-local, and the
  # editor draws its panel at the pane's corner (spex 347).
  defp tags_field_at! do
    {lx, ly} = AppReset.element_origin!(:tag_editor)
    {pane_left, pane_top, _w, _h} = AppReset.element_rect!(:editor_panel)
    {pane_left + lx, pane_top + ly}
  end

  defp gone?(regex, tries \\ 15) do
    cond do
      not Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex)) -> true
      tries > 0 -> Process.sleep(200) |> then(fn _ -> gone?(regex, tries - 1) end)
      true -> false
    end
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

    scenario "at 960×640, the details editor" do
      given_ "a 960×640 window, the editor open on a TODO, its Tags pressed", context do
        AppReset.reset!()
        ViewportResizer.resize(960, 640)
        Process.sleep(800)
        todos = AppReset.todos()
        tags = tags_of(todos, @edited)
        assert is_list(tags), "the fixture has no #{inspect(@edited)}"

        rest =
          todos.all
          |> Enum.reject(&(&1.title == @edited))
          |> Enum.map(&{&1.uuid, &1.title, &1.tags, &1.data, &1.status})
          |> Enum.sort()

        AppReset.click_todo!(@edited)
        assert AppReset.wait_for_on_screen?([:edit_todo]), "the pane is not drawn"
        Process.sleep(400)
        AppReset.press_element!(:edit_todo)
        assert AppReset.wait_for_on_screen?([:tag_editor]), "Edit did not open the editor"
        Process.sleep(400)
        {tx, ty} = tags_field_at!()
        AppReset.focus_point!({tx + 85, ty + 16})
        Process.sleep(300)
        {:ok, Map.merge(context, %{tags: tags, rest: rest})}
      end

      when_ "a 51-letter label is typed", context do
        Keyboard.type(@editor_tag)
        Process.sleep(600)

        assert AppReset.wait_for_text_matching?(~r/^\+ new tag .*…$/),
               "the long label drew no cut \"+ new tag …\" row"

        {:ok, context}
      end

      when_ "its \"+ new tag …\" row is pressed, then Save", context do
        AppReset.press_element!(:tag_new)
        Process.sleep(700)
        assert AppReset.view().dialog == nil, "the press opened a dialog"

        # The row goes once pressed. This does not prove the press added the
        # label: the editor also keeps a label left typed in its field (a
        # press that only blurred it would still store it whole). What it
        # proves is F-035's loss: a press adding the cut label stores that.
        assert gone?(~r/^\+ new tag hhhh/),
               "the row press added nothing: \"+ new tag …\" is still drawn"

        AppReset.press_element!(:save_todo)
        {:ok, context}
      end

      then_ "the TODO keeps its labels and gains every typed letter, and no other TODO changed",
            context do
        want = Enum.sort(context.tags ++ [@editor_tag])

        assert AppReset.wait_for_todos(&(Enum.sort(tags_of(&1, @edited) || []) == want)),
               "tags now: #{inspect(tags_of(AppReset.todos(), @edited))}, want #{inspect(want)}"

        rest =
          AppReset.todos().all
          |> Enum.reject(&(&1.title == @edited))
          |> Enum.map(&{&1.uuid, &1.title, &1.tags, &1.data, &1.status})
          |> Enum.sort()

        assert rest == context.rest, "a TODO other than #{inspect(@edited)} changed"
        {:ok, context}
      end
    end
  end
end
