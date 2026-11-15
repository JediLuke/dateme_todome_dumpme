defmodule TodoMe.DeleteConfirmLateSubtaskSpex do
  @moduledoc """
  A subtask another memex client adds while the delete confirm is open
  outlives its parent the way "Just this one" leaves one: moved up a level,
  with a history line, and no link left pointing at the deleted TODO.

  From QA B-319 (shift 20261017-042001): the confirm counted the subtree
  once, when it opened, so its plain Delete wrote a bare delete. The late
  child stayed in storage as a subtask of a deleted TODO, with no history
  line saying where it went.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @parent "Old idea"
  @child "Child from another client"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  defp subtask_of(todo),
    do: Enum.filter(todo.links || [], &(to_string(Map.get(&1, :kind)) == "subtask_of"))

  spex "The delete confirm and a subtask added while it asks",
    description: "the late child moves up a level instead of pointing at a deleted parent",
    tags: [:delete, :subtasks, :memex] do
    scenario "another client adds a subtask, then the confirm's Delete is pressed" do
      given_ "\"Old idea\" open, its delete confirm asking with no subtasks", context do
        AppReset.reset!()
        parent = AppReset.todo!(@parent)
        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        assert AppReset.wait_for_on_screen?([:delete_todo]), "the pane's Delete is not on screen"
        Process.sleep(300)
        Probes.click_element("delete_todo")
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"
        assert AppReset.wait_for_on_screen?([:confirm_delete_yes]), "the confirm is not on screen"
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "another client adds a subtask, and the confirm's Delete is pressed", context do
        # Setup, not the gesture under test: another client's write.
        child = MemexSeeder.add_subtask_as_another_client!(@parent, @child)
        Process.sleep(300)
        Probes.click_element("confirm_delete_yes")
        {:ok, Map.put(context, :child, child)}
      end

      then_ "the parent is gone and its late child is top-level, saying so", context do
        assert AppReset.wait_for_todos(
                 &(not Enum.any?(&1.all, fn t -> t.uuid == context.parent.uuid end))
               ),
               "the parent was not deleted"

        child = stored(context.child)
        assert child, "the late child went with its parent"

        assert subtask_of(child) == [],
               "the child still points at the deleted parent: #{inspect(child.links)}"

        assert Enum.any?(child.history || [], &(&1.log =~ ~r/^Parent: /)),
               "no history line says the child moved: #{inspect(child.history)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
