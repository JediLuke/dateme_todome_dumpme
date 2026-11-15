defmodule TodoMe.PaneBlockedByPickerSpex do
  @moduledoc """
  The details pane's "+ blocked by…" field, in its foot right of Delete:
  three letters list the TODOs the open one could wait on just above it; a
  press on one (or Enter for the first) stores the `blocked_by` link and the
  status line says so. A pick that would close a loop is refused, with the
  store's reason on the status line, and nothing is written. Esc empties it.

  From QA B-275 piece 3b (INBOX U-011): before it, nothing on screen could
  set a blocked-by link.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Fix the leaking tap"
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp open_and_type!(title, query) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking the row did not open #{title}"

    assert AppReset.wait_for_on_screen?([:blocker_pick_field])
    Process.sleep(300)
    AppReset.click_element_at!(:blocker_pick_field)

    assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    Keyboard.type(query)
  end

  defp status_text do
    case AppReset.view().status_message do
      %{text: text} -> text
      _none -> nil
    end
  end

  spex "Blocked by picker",
    description: "the pane's foot field sets a blocked-by link, by mouse or Enter",
    tags: [:links, :details] do
    scenario "a press on a listed TODO makes the open one wait on it" do
      given_ "\"#{@waiting}\" is open and \"cobalt\" is typed in the field", context do
        AppReset.reset!()
        open_and_type!(@waiting, "cobalt")
        {:ok, context}
      end

      when_ "the listed TODO is pressed", context do
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        assert AppReset.wait_for_text?(@blocker)
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_0)
        {:ok, context}
      end

      then_ "the link is stored, the pane says Blocked by, and the status line says so",
            context do
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), waiting.uuid))}"

        assert AppReset.wait_for_view(&(status_text_of(&1) == ~s(Now blocked by "#{@blocker}"))),
               "status line: #{inspect(status_text())}"

        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/), "no \"Blocked by\" line"
        {:ok, context}
      end
    end

    scenario "Enter takes the first listed TODO" do
      given_ "\"#{@waiting}\" is open and \"cobalt\" is typed in the field", context do
        AppReset.reset!()
        open_and_type!(@waiting, "cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        {:ok, context}
      end

      when_ "Enter is pressed in the field", context do
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the link is stored", context do
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), waiting.uuid))}"

        {:ok, context}
      end
    end

    scenario "a pick that would close a loop is refused and says why" do
      given_ "\"#{@waiting}\" already waits on \"#{@blocker}\"", context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        # Setup, not the gesture under test.
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
               "the setup link was never stored"

        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      when_ "\"#{@blocker}\" is opened and \"#{@waiting}\" picked in its field", context do
        open_and_type!(@blocker, "leaking")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_0)
        {:ok, context}
      end

      then_ "nothing is written, and the status line names the loop", context do
        assert AppReset.wait_for_todos(fn todos ->
                 is_binary(todos.last_error) and todos.last_error =~ "Would make a loop"
               end),
               "error: #{inspect(AppReset.todos().last_error)}"

        Process.sleep(300)
        assert blocker_uuids(AppReset.todos(), context.blocker.uuid) == []

        refute status_text() == ~s(Now blocked by "#{@waiting}"),
               "a refused pick claimed success"

        {:ok, context}
      end
    end

    scenario "Esc empties the field and links nothing" do
      given_ "\"#{@waiting}\" is open and \"cobalt\" is typed in the field", context do
        AppReset.reset!()
        open_and_type!(@waiting, "cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the list has the keyboard, the rows are gone, and nothing is linked", context do
        assert AppReset.wait_for_view(&(&1.focus == :list))
        # The box's heading, not the row ids: a dropped primitive's id can
        # linger in the semantic table.
        assert AppReset.wait_for_no_text?("Blocked by \u2014 click"), "the rows stayed up"
        # The field's own line, not "Plan the cobalt expedition" (a substring).
        Process.sleep(300)

        refute AppReset.wait_for_text_matching?(~r/^cobalt$/, 300),
               "Esc left the query in the field"

        waiting = AppReset.todo!(@waiting)
        assert blocker_uuids(AppReset.todos(), waiting.uuid) == []
        {:ok, context}
      end
    end
  end

  defp status_text_of(view) do
    case view.status_message do
      %{text: text} -> text
      _none -> nil
    end
  end
end
