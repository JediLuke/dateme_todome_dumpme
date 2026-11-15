defmodule TodoMe.DeleteBlockerSaysSpex do
  @moduledoc """
  The delete confirm says how many open TODOs the one being deleted blocks:
  "It blocks 2 open TODOs." Deleting it anyway leaves the waiting TODOs'
  links in storage (they just stop counting), and a TODO that blocks nothing
  open is asked about as before, with no such line.

  From QA B-275 piece 6 (INBOX U-011, Deleting: "The delete confirm says how
  many TODOs the one being deleted blocks"). Before it the question named
  only the title.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @blocker "Fix the leaking tap"
  @waiting "Water the plants"
  @second_waiting "Read Widgex guide"
  @done_waiting "Shipped it"
  @child "Order the replacement washer"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Deleting a blocker says what waits on it",
    description: "the delete confirm counts the open TODOs waiting on the TODO",
    tags: [:links, :delete] do
    scenario "two open TODOs and one done TODO wait on it; Delete keeps their links" do
      given_ "\"#{@blocker}\" blocks two open TODOs and a done one, open in the pane",
             context do
        AppReset.reset!()
        blocker = AppReset.todo!(@blocker)
        waiting = AppReset.todo!(@waiting)
        second = AppReset.todo!(@second_waiting)
        done_waiting = AppReset.todo!(@done_waiting)
        assert done_waiting.status == "done", "the fixture's statuses changed"

        # Setup, not the gesture under test: the picker has its own spex (182).
        for w <- [waiting, second, done_waiting], do: TodoStore.add_blocker(w.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn _todos ->
                 Enum.all?(
                   [waiting, second, done_waiting],
                   &(blocked_by(&1.uuid) == [blocker.uuid])
                 )
               end),
               "the links were never stored"

        assert AppReset.wait_for_text?(@blocker)
        Process.sleep(300)
        AppReset.click_todo!(@blocker)
        assert AppReset.wait_for_view(&(&1.selected_uuid == blocker.uuid))
        Process.sleep(400)
        {:ok, Map.merge(context, %{blocker: blocker, waiters: [waiting, second, done_waiting]})}
      end

      when_ "the pane's Delete is pressed", context do
        AppReset.click_element_at!(:delete_todo)
        {:ok, context}
      end

      then_ "the confirm says it blocks the two open ones", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"

        assert AppReset.wait_for_text?("It blocks 2 open TODOs."),
               "the delete confirm does not say what waits on it"

        {:ok, context}
      end

      when_ "Delete is pressed in the confirm", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_yes)
        {:ok, context}
      end

      then_ "it is gone, and every waiting TODO keeps its link", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.blocker.uuid))
               end),
               "the blocker was not deleted"

        for w <- context.waiters do
          assert blocked_by(w.uuid) == [context.blocker.uuid],
                 "#{w.title} lost its link: #{inspect(blocked_by(w.uuid))}"
        end

        {:ok, context}
      end
    end

    scenario "a TODO that blocks nothing open is asked about as before" do
      given_ "\"#{@second_waiting}\", which blocks nothing, open in the pane", context do
        AppReset.reset!()
        todo = AppReset.todo!(@second_waiting)
        assert AppReset.wait_for_text?(@second_waiting)
        Process.sleep(300)
        AppReset.click_todo!(@second_waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(400)
        {:ok, context}
      end

      when_ "the pane's Delete is pressed", context do
        AppReset.click_element_at!(:delete_todo)
        {:ok, context}
      end

      then_ "the confirm has no blocks line; Keep closes it", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"
        assert AppReset.wait_for_text?("Delete this TODO?")
        refute AppReset.wait_for_text_matching?(~r/^It blocks/, 600)
        Process.sleep(200)
        AppReset.click_element_at!(:confirm_delete_no)
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Keep did not close"
        {:ok, context}
      end
    end

    # QA B-303: Delete all takes the subtasks too, so what waits on *them*
    # stops waiting as well. The question used to count the parent's only.
    scenario "a parent whose subtask blocks an open TODO says so before Delete all" do
      given_ "\"#{@second_waiting}\" has a subtask that \"#{@waiting}\" waits on", context do
        AppReset.reset!()
        parent = AppReset.todo!(@second_waiting)
        waiting = AppReset.todo!(@waiting)
        TodoStore.add_subtask(parent.uuid, @child)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child))
               end),
               "the subtask was never stored"

        child = AppReset.todo!(@child)
        TodoStore.add_blocker(waiting.uuid, child.uuid)

        assert AppReset.wait_for_todos(fn _todos -> blocked_by(waiting.uuid) == [child.uuid] end),
               "the link was never stored"

        assert AppReset.wait_for_text?(@second_waiting)
        Process.sleep(300)
        AppReset.click_todo!(@second_waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        Process.sleep(400)
        {:ok, Map.merge(context, %{parent: parent, child: child, waiting: waiting})}
      end

      when_ "the pane's Delete is pressed", context do
        AppReset.click_element_at!(:delete_todo)
        {:ok, context}
      end

      then_ "the confirm says its subtasks block one open TODO", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"
        assert AppReset.wait_for_text?("It has 1 subtask.")
        refute AppReset.wait_for_text_matching?(~r/^It blocks/, 600)

        assert AppReset.wait_for_text?("Its subtasks block 1 open TODO."),
               "the confirm does not say Delete all would take a blocker"

        {:ok, context}
      end

      when_ "Delete all is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_all)
        {:ok, context}
      end

      then_ "both are gone and the waiting TODO keeps its link", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid in [context.parent.uuid, context.child.uuid]))
               end),
               "Delete all did not take the subtree"

        assert blocked_by(context.waiting.uuid) == [context.child.uuid]
        {:ok, context}
      end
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
