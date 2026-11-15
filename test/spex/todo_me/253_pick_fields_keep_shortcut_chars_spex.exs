defmodule TodoMe.PickFieldsKeepShortcutCharsSpex do
  @moduledoc """
  Characters that are also shortcuts, typed with a real keyboard's key
  press, codepoint and release into the details pane's two pick fields,
  "+ blocked by…" and "↳ make subtask of…".

  Spex 33 covers the New TODO title, the editor title, the search bar and
  "+ add a subtask…"; the two pick fields came later (QA B-275 piece 3b,
  Q-025 piece c) and no spex typed a shortcut into them (C-02 pass 3, shift
  20261017-222001). A space is typed inside the query that is picked, so a
  space taken as "complete" would leave a query that lists nothing.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @shortcuts "x?<>jke "
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp link_uuids(todos, uuid, kind) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: k, uuid: u} <- links, to_string(k) == kind, do: u

      _none ->
        []
    end
  end

  defp statuses(todos), do: Map.new(todos.all, &{&1.uuid, &1.status})

  defp open_and_focus!(title, field, focus) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking the row did not open #{title}"

    assert AppReset.wait_for_on_screen?([field])
    Process.sleep(300)
    AppReset.click_element_at!(field)

    assert AppReset.wait_for_view(&(&1.focus == focus)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    # Keys within ~40 ms of the press are dropped (STATE: B-318 craft).
    Process.sleep(200)
    uuid
  end

  defp type_shortcuts_and_erase! do
    before = AppReset.todos()
    Keyboard.type(@shortcuts)
    Process.sleep(500)
    {before, AppReset.view(), AppReset.todos()}
  end

  defp assert_nothing_reacted!({before, view, now}, uuid, focus) do
    assert view.dialog == nil, "a keystroke opened #{inspect(view.dialog)}"
    refute view.editing?, "a keystroke opened the editor"
    assert view.mode == :list, "a keystroke switched the view to #{inspect(view.mode)}"
    assert view.selected_uuid == uuid, "a keystroke opened another TODO"
    assert view.focus == focus, "a keystroke took the keyboard to #{inspect(view.focus)}"
    assert now.cursor == before.cursor, "typing moved the list cursor"
    assert statuses(now) == statuses(before), "typing changed a status"
  end

  defp erase!(n) do
    for _ <- 1..n do
      Keyboard.chord(:key_backspace)
      Process.sleep(30)
    end
  end

  spex "Shortcut characters in the pane's pick fields",
    description: "\"+ blocked by…\" and \"make subtask of…\" keep every character",
    tags: [:keyboard, :links, :details] do
    scenario "\"+ blocked by…\" keeps shortcut characters and a space" do
      given_ "\"Fix the leaking tap\" is open and its \"+ blocked by…\" field pressed",
             context do
        AppReset.reset!()
        uuid = open_and_focus!("Fix the leaking tap", :blocker_pick_field, :blocker_pick)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "shortcut characters are typed", context do
        {:ok, Map.put(context, :typed, type_shortcuts_and_erase!())}
      end

      then_ "no command ran and the field still has the keyboard", context do
        assert_nothing_reacted!(context.typed, context.uuid, :blocker_pick)
        {:ok, context}
      end

      when_ "they are erased, \"the cob\" is typed and Enter pressed", context do
        erase!(String.length(@shortcuts))
        Keyboard.type("the cob")
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO now waits on \"#{@blocker}\"", context do
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(
                 &(link_uuids(&1, context.uuid, "blocked_by") == [blocker.uuid])
               ),
               "blocked by: #{inspect(link_uuids(AppReset.todos(), context.uuid, "blocked_by"))}"

        {:ok, context}
      end
    end

    scenario "\"make subtask of…\" keeps shortcut characters and a space" do
      given_ "\"Water the plants\" is open and its \"make subtask of…\" field pressed",
             context do
        AppReset.reset!()
        uuid = open_and_focus!("Water the plants", :parent_pick_field, :parent_pick)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "shortcut characters are typed", context do
        {:ok, Map.put(context, :typed, type_shortcuts_and_erase!())}
      end

      then_ "no command ran and the field still has the keyboard", context do
        assert_nothing_reacted!(context.typed, context.uuid, :parent_pick)
        {:ok, context}
      end

      when_ "they are erased, \"the cob\" is typed and Enter pressed", context do
        erase!(String.length(@shortcuts))
        Keyboard.type("the cob")
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is now a subtask of \"#{@blocker}\"", context do
        parent = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(
                 &(link_uuids(&1, context.uuid, "subtask_of") == [parent.uuid])
               ),
               "subtask of: #{inspect(link_uuids(AppReset.todos(), context.uuid, "subtask_of"))}"

        {:ok, context}
      end
    end
  end
end
