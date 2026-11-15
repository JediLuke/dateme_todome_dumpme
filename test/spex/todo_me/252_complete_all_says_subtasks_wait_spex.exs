defmodule TodoMe.CompleteAllSaysSubtasksWaitSpex do
  @moduledoc """
  The complete confirm on a parent says when its open subtasks still wait on
  open TODOs outside it: "Its subtasks are blocked by 1 open TODO." Complete
  all finishes those subtasks too, so the question has to say they wait, as
  completing any one of them alone would ask. A subtask waiting on a sibling
  that Complete all finishes with it gets no such line.

  From QA B-369 (INBOX U-011, Completing: "Completing a waiting TODO asks
  first"). Before it the question said only "It has 1 open subtask.", and
  Complete all quietly finished a subtask whose blocker was still open: the
  complete side of what B-303 fixed in the delete confirm.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @parent "Read Widgex guide"
  @blocker "Fix the leaking tap"
  @child "Order the replacement washer"
  @sibling "Fit the replacement washer"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Complete all says when the subtasks wait",
    description:
      "the complete confirm counts the open TODOs outside a parent its subtasks wait on",
    tags: [:links, :complete, :subtasks] do
    scenario "a subtask waits on an open TODO elsewhere; Complete all leaves that TODO open" do
      given_ "\"#{@parent}\" has a subtask that waits on \"#{@blocker}\"", context do
        AppReset.reset!()
        parent = AppReset.todo!(@parent)
        blocker = AppReset.todo!(@blocker)
        child = add_subtask!(parent, @child)

        # Setup, not the gesture under test: the picker has its own spex (182).
        TodoStore.add_blocker(child.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn _todos -> blocked_by(child.uuid) == [blocker.uuid] end),
               "the link was never stored"

        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        {:ok, Map.merge(context, %{parent: parent, blocker: blocker, child: child})}
      end

      when_ "the parent's checkbox is ticked", context do
        AppReset.click_checkbox!(@parent)
        {:ok, context}
      end

      then_ "the confirm says its subtask waits on one open TODO", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "ticking a parent with an open subtask did not ask"

        assert AppReset.wait_for_text?("It has 1 open subtask.")
        refute AppReset.wait_for_text_matching?(~r/^It's blocked by/, 600)

        assert AppReset.wait_for_text?("Its subtasks are blocked by 1 open TODO."),
               "the confirm does not say Complete all would finish a waiting subtask"

        {:ok, context}
      end

      when_ "Complete all is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_all)
        {:ok, context}
      end

      then_ "the parent and its subtask are done; the blocker is still open", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 status(context.parent) == "done" and status(context.child) == "done"
               end),
               "Complete all did not finish the subtree"

        refute status(context.blocker) in ["done", "cancelled"]
        assert blocked_by(context.child.uuid) == [context.blocker.uuid]
        {:ok, context}
      end
    end

    scenario "a subtask waiting on its sibling gets no such line" do
      given_ "\"#{@parent}\" has two subtasks, the second waiting on the first", context do
        AppReset.reset!()
        parent = AppReset.todo!(@parent)
        first = add_subtask!(parent, @child)
        second = add_subtask!(parent, @sibling)
        TodoStore.add_blocker(second.uuid, first.uuid)

        assert AppReset.wait_for_todos(fn _todos -> blocked_by(second.uuid) == [first.uuid] end),
               "the link was never stored"

        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the parent's checkbox is ticked", context do
        AppReset.click_checkbox!(@parent)
        {:ok, context}
      end

      then_ "the confirm counts the two subtasks and nothing they wait on", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)), "the tick did not ask"
        assert AppReset.wait_for_text?("It has 2 open subtasks.")
        refute AppReset.wait_for_text_matching?(~r/^Its subtasks are blocked/, 600)
        Process.sleep(200)
        AppReset.click_element_at!(:confirm_complete_no)
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        {:ok, context}
      end
    end
  end

  defp add_subtask!(parent, title) do
    TodoStore.add_subtask(parent.uuid, title)

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == title)) end),
           "the subtask #{title} was never stored"

    AppReset.todo!(title)
  end

  defp status(todo),
    do: Enum.find(AppReset.todos().all, &(&1.uuid == todo.uuid)).status

  defp blocked_by(uuid) do
    case Enum.find(AppReset.todos().all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end
end
