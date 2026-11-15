defmodule TodoMe.WaitingStatusKeysSpex do
  @moduledoc """
  `<` and `>` step a TODO waiting on a blocker from its own status, as they
  did before the board drew waiting TODOs in Blocked: `>` on a waiting
  In-progress TODO is Blocked, never straight to Done, and `<` from In
  progress reaches Untriaged.

  From QA B-285 (found from Q-050's note). B-275 piece 4a drew a waiting
  TODO in the board's Blocked column, and the keys stepped from that column,
  so in the list one `>` completed a TODO and `<` did nothing.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Water the plants"
  @blocker "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "< and > on a waiting TODO",
    description: "the status keys step a waiting TODO from its own status",
    tags: [:links, :keyboard] do
    scenario "a waiting In-progress TODO, stepped by keys in the list" do
      given_ "\"#{@waiting}\" (In progress) waits on \"#{@blocker}\", the cursor on it",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        assert waiting.status == "in_progress", "the fixture's status changed"

        # Setup, not the gesture under test: the picker has its own spex (182).
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.uuid == waiting.uuid and
                     Enum.any?(todo.links || [], &(to_string(&1.kind) == "blocked_by"))
                 end)
               end),
               "the link was never stored"

        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid))
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid)), "Esc did not close the pane"
        assert AppReset.todos().cursor == waiting.uuid
        Process.sleep(300)
        {:ok, Map.put(context, :waiting, waiting)}
      end

      when_ "> is typed", context do
        Keyboard.type(">")
        {:ok, context}
      end

      then_ "it is Blocked, not Done", context do
        assert AppReset.wait_for_todos(fn _ -> status(context) != "in_progress" end),
               "> changed nothing"

        assert status(context) == "blocked",
               "> on a waiting In-progress TODO set #{inspect(status(context))}, not Blocked"

        {:ok, context}
      end

      when_ "< is typed twice", context do
        Process.sleep(300)
        Keyboard.type("<")

        assert AppReset.wait_for_todos(fn _ -> status(context) == "in_progress" end),
               "< from Blocked set #{inspect(status(context))}, not In progress"

        Process.sleep(300)
        Keyboard.type("<")
        {:ok, context}
      end

      then_ "it reaches Untriaged", context do
        assert AppReset.wait_for_todos(fn _ -> status(context) == nil end),
               "< from In progress set #{inspect(status(context))}, not Untriaged"

        {:ok, context}
      end

      when_ "> is typed again", context do
        Process.sleep(300)
        Keyboard.type(">")
        {:ok, context}
      end

      then_ "it is back In progress, still waiting", context do
        assert AppReset.wait_for_todos(fn _ -> status(context) == "in_progress" end),
               "> from Untriaged set #{inspect(status(context))}, not In progress"

        {:ok, context}
      end
    end
  end

  defp status(context) do
    AppReset.todos().all |> Enum.find(&(&1.uuid == context.waiting.uuid)) |> Map.get(:status)
  end
end
