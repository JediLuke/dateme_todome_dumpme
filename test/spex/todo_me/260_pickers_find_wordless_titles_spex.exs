defmodule TodoMe.PickersFindWordlessTitlesSpex do
  @moduledoc """
  A TODO whose title has no letters or digits ("☕☕☕", "???") can be found
  by the details pane's pickers: typing its text in "+ blocked by…" or
  "↳ make subtask of…" lists it, and a press or Enter takes it.

  From QA B-376: the pickers matched on words of letters and digits only,
  so such a title had no words and no query could ever list it; it could
  not be made a blocker or a parent from the screen.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Fix the leaking tap"
  @cups "☕☕☕"
  @marks "???"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  defp linked(todo, kind) do
    for %{kind: k, uuid: u} <- todo.links || [], to_string(k) == kind, do: u
  end

  # Setup through the store, not the gesture under test.
  defp create!(title) do
    TodoStore.create_todo(%{title: title})
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end))
  end

  defp open!(title) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking the row did not open #{title}"
  end

  defp focus_field!(field, focus) do
    assert AppReset.wait_for_on_screen?([field])
    Process.sleep(300)
    AppReset.click_element_at!(field)

    assert AppReset.wait_for_view(&(&1.focus == focus)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    Process.sleep(200)
  end

  spex "Pickers find a title with no words",
    description: "emoji or punctuation alone is matched as text in the pane's pickers",
    tags: [:links, :details, :subtasks] do
    scenario "\"☕☕☕\" typed in + blocked by… lists that TODO, and a press links it" do
      given_ "a TODO titled #{@cups}, and \"#{@waiting}\" open", context do
        AppReset.reset!()
        create!(@cups)
        open!(@waiting)
        {:ok, context}
      end

      when_ "#{@cups} is typed in the field and the listed TODO pressed", context do
        focus_field!(:blocker_pick_field, :blocker_pick)
        # No key makes ☕: it comes as an emoji picker sends it.
        Keyboard.compose(@cups)

        assert AppReset.wait_for_text?("Blocked by — click"),
               "typing #{@cups} listed no TODOs"

        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_0)
        {:ok, context}
      end

      then_ "\"#{@waiting}\" waits on #{@cups}", context do
        cups = stored(@cups)

        assert AppReset.wait_for_todos(fn _ ->
                 linked(stored(@waiting), "blocked_by") == [cups.uuid]
               end),
               "links now: #{inspect(stored(@waiting).links)}"

        {:ok, context}
      end
    end

    scenario "\"???\" typed in make subtask of… lists that TODO, and Enter moves under it" do
      given_ "a TODO titled #{@marks}, and \"#{@waiting}\" open", context do
        AppReset.reset!()
        create!(@marks)
        open!(@waiting)
        {:ok, context}
      end

      when_ "#{@marks} is typed with real keys and Enter pressed", context do
        focus_field!(:parent_pick_field, :parent_pick)
        Keyboard.type(@marks)

        assert AppReset.wait_for_text?("Make subtask of — click"),
               "typing #{@marks} listed no TODOs"

        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "\"#{@waiting}\" is a subtask of #{@marks}, and ? never opened Help", context do
        marks = stored(@marks)

        assert AppReset.wait_for_todos(fn _ ->
                 linked(stored(@waiting), "subtask_of") == [marks.uuid]
               end),
               "links now: #{inspect(stored(@waiting).links)}"

        refute AppReset.view().dialog == :help
        {:ok, context}
      end
    end
  end
end
