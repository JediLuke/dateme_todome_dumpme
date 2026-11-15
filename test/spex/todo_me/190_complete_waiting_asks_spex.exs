defmodule TodoMe.CompleteWaitingAsksSpex do
  @moduledoc """
  Completing a TODO that still waits on open blockers asks first: "It's
  blocked by N open TODOs.", with Cancel and Complete anyway. Cancel changes
  nothing; Complete anyway finishes only that TODO, and its blockers stay
  open. The list's checkbox and the details pane's Status dropdown both ask.

  From QA B-275 piece 6 (INBOX U-011: "Completing a TODO that is still
  waiting": "Ask first", on every route to Done, as Q-023 made completing a
  parent ask). Before it a waiting TODO was ticked done without a word.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @waiting "Water the plants"
  @blocker "Fix the leaking tap"
  @second_blocker "Pay the electricity bill"
  # Untriaged, In progress, Blocked, Done, Cancelled
  @done_index 3

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Completing a waiting TODO asks",
    description:
      "the checkbox and the Status dropdown ask before finishing a TODO with open blockers",
    tags: [:links, :complete] do
    scenario "the list's checkbox asks; Cancel keeps it open, Complete anyway finishes only it" do
      given_ "\"#{@waiting}\" waits on two open TODOs", context do
        {:ok, Map.merge(context, waiting!())}
      end

      when_ "its checkbox is ticked", context do
        AppReset.click_checkbox!(@waiting)
        {:ok, context}
      end

      then_ "the confirm says how many it waits on, and nothing has changed yet", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "ticking a waiting TODO did not ask"

        assert AppReset.wait_for_text?("It's blocked by 2 open TODOs."),
               "the confirm does not say what it waits on"

        assert AppReset.wait_for_text?("Complete anyway")
        assert statuses(context) == {"in_progress", :open, :open}
        {:ok, context}
      end

      when_ "Cancel is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_no)
        {:ok, context}
      end

      then_ "it is still In progress", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        Process.sleep(300)
        assert statuses(context) == {"in_progress", :open, :open}
        {:ok, context}
      end

      when_ "its checkbox is ticked again, then Complete anyway", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@waiting)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "only it is done: its blockers are still open, its links kept", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == {"done", :open, :open}
               end),
               "after Complete anyway: #{inspect(statuses(context))}"

        assert length(blocked_by(context.waiting.uuid)) == 2
        {:ok, context}
      end
    end

    scenario "Done from the details pane's Status dropdown asks too" do
      given_ "\"#{@waiting}\" waits on two open TODOs, open in the pane", context do
        context = Map.merge(context, waiting!())
        AppReset.click_todo!(@waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.waiting.uuid))
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Done is chosen from its Status dropdown", context do
        AppReset.choose_option!(:status_select, @done_index)
        {:ok, context}
      end

      then_ "the confirm asks, and nothing has changed yet", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "choosing Done on a waiting TODO did not ask"

        assert AppReset.wait_for_text?("It's blocked by 2 open TODOs.")
        assert statuses(context) == {"in_progress", :open, :open}
        {:ok, context}
      end

      when_ "Complete anyway is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "it is done and its blockers are not", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == {"done", :open, :open}
               end),
               "after Complete anyway: #{inspect(statuses(context))}"

        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: the picker has its own spex (182).
  defp waiting! do
    AppReset.reset!()
    waiting = AppReset.todo!(@waiting)
    blocker = AppReset.todo!(@blocker)
    second = AppReset.todo!(@second_blocker)
    assert waiting.status == "in_progress", "the fixture's status changed"
    TodoStore.add_blocker(waiting.uuid, blocker.uuid)
    TodoStore.add_blocker(waiting.uuid, second.uuid)

    assert AppReset.wait_for_todos(fn _todos -> length(blocked_by(waiting.uuid)) == 2 end),
           "the links were never stored"

    assert AppReset.wait_for_text?(@waiting)
    Process.sleep(400)
    %{waiting: waiting, blocker: blocker, second: second}
  end

  # The waiting TODO's status; each blocker :open unless done or cancelled.
  defp statuses(%{waiting: waiting, blocker: blocker, second: second}) do
    {status_of(waiting.uuid), openness(blocker.uuid), openness(second.uuid)}
  end

  defp openness(uuid) do
    if status_of(uuid) in ["done", "cancelled"], do: status_of(uuid), else: :open
  end

  defp status_of(uuid) do
    case Enum.find(AppReset.todos().all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> todo.status
    end
  end

  defp blocked_by(uuid) do
    case Enum.find(AppReset.todos().all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end
end
