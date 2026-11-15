defmodule TodoMe.NewSubtaskButtonSpex do
  @moduledoc """
  The details pane's "New subtask…" button opens the New TODO dialog with
  the open TODO already chosen as the parent: the dialog says so ("↳
  <parent>"), its × takes the parent off again, and Create makes the child
  in one write, its parent opened in the list so the new row is seen.

  From QA Q-025 piece a (the user's answer: "a button which is like "new
  subtask" and this would pop up the "new todo" modal but pre-populated so
  it automatically makes it a subtask of the parent").
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @child "Book the cobalt ferry"
  @loose "Pack the cobalt boots"
  @bill "Pay the electricity bill"
  @hidden "Find the meter number"
  @doomed "Old idea"
  @orphan "Outlive the old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "New subtask from the details pane",
    description: "the pane's button opens New TODO pre-filled with the parent",
    tags: [:subtasks, :details, :create] do
    scenario "Create makes a subtask of the open TODO" do
      given_ "the parent's details pane is open", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid)),
               "clicking the parent's row did not open it"

        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "New subtask… is pressed and a title typed", context do
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(300)
        AppReset.click_element_at!(:new_subtask)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New subtask… did not open the New TODO dialog"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(200)
        Keyboard.type(@child)
        {:ok, context}
      end

      then_ "the dialog names the parent", context do
        assert AppReset.wait_for_text?("New subtask"), "the heading does not say New subtask"
        assert AppReset.wait_for_text?("↳ " <> @parent), "the dialog does not name the parent"
        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds the child under the parent, and the list shows it", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @child and subtask_of(&1) == context.parent.uuid)
                 )
               end),
               "no child of #{inspect(@parent)} was created: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @child)))

        assert AppReset.wait_for_todos(
                 &Enum.any?(&1.visible, fn todo -> todo.title == @child end)
               ),
               "the parent was not opened in the list to show its new subtask"

        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the dialog stayed open"
        assert AppReset.view().selected_uuid == context.parent.uuid
        {:ok, context}
      end
    end

    scenario "the dialog's × makes it a top-level TODO" do
      given_ "the dialog opened from the parent's New subtask…", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        AppReset.click_element_at!(:new_subtask)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        assert AppReset.wait_for_text?("↳ " <> @parent)
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "the × beside the parent is pressed, a title typed and Create pressed", context do
        Process.sleep(200)
        AppReset.click_element_at!(:dialog_parent_clear)

        assert AppReset.wait_for_no_text?("↳ " <> @parent),
               "the parent is still named after its ×"

        # The press on the × blurred the title, which takes the keyboard back
        # once that blur has landed (QA B-125's 120 ms); then it types again.
        Process.sleep(300)
        Keyboard.type(@loose)
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds a top-level TODO", context do
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn todo -> todo.title == @loose end)),
               "no TODO #{inspect(@loose)} was created: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        loose = Enum.find(AppReset.todos().all, &(&1.title == @loose))
        assert subtask_of(loose) == nil, "it was still made a subtask: #{inspect(loose.links)}"
        {:ok, context}
      end
    end

    scenario "a parent deleted while the dialog is open is no longer named" do
      given_ "the dialog opened from a TODO's New subtask…", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@doomed)
        assert AppReset.wait_for_text?(@doomed)
        Process.sleep(300)
        AppReset.click_todo!(@doomed)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        AppReset.click_element_at!(:new_subtask)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_text?("\u21b3 " <> @doomed)
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "another client deletes the parent", context do
        # Not the gesture under test: a second client's write.
        TodoStore.delete_todo(context.parent.uuid)

        assert AppReset.wait_for_todos(
                 &(not Enum.any?(&1.visible, fn todo -> todo.uuid == context.parent.uuid end))
               )

        {:ok, context}
      end

      then_ "the dialog stops naming it, and Create makes a top-level TODO", context do
        assert AppReset.wait_for_no_text?("\u21b3 " <> @doomed),
               "the dialog still names the deleted parent"

        Process.sleep(200)
        Keyboard.type(@orphan)
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn todo -> todo.title == @orphan end))
        orphan = Enum.find(AppReset.todos().all, &(&1.title == @orphan))
        assert subtask_of(orphan) == nil, "linked to a deleted parent: #{inspect(orphan.links)}"
        {:ok, context}
      end
    end

    scenario "a new subtask the filter hides still says whose subtask it is" do
      given_ "a P2 TODO's pane open under the High priority filter", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@bill)
        TodoStore.set_filter(:high_priority)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :high_priority and
                   Enum.any?(todos.visible, &(&1.title == @bill))
               end)

        Process.sleep(300)
        AppReset.click_todo!(@bill)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "an unprioritised subtask is made through New subtask…", context do
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        AppReset.click_element_at!(:new_subtask)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(200)
        Keyboard.type(@hidden)
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the status line names the parent and says the filter hides it", context do
        expected =
          ~s(Created "#{@hidden}" as a subtask of "#{@bill}": hidden by the High priority filter)

        assert AppReset.wait_for_view(&match?(%{text: ^expected}, &1.status_message)),
               "status: #{inspect(AppReset.view().status_message)}"

        assert Enum.any?(
                 AppReset.todos().all,
                 &(&1.title == @hidden and subtask_of(&1) == context.parent.uuid)
               )

        {:ok, context}
      end
    end
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end
end
