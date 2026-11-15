defmodule TodoMe.CompleteDeleteSpex do
  @moduledoc """
  Completing and deleting, by mouse and by keyboard.

  One-click completion is the feature three of the four earlier iterations
  drew but never wired up, so the checkbox is clicked here rather than assumed.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Completing and deleting", description: "both paths reach storage", tags: [:complete] do
    scenario "the checkbox on a card completes it" do
      when_ "the checkbox is clicked", context do
        todo = AppReset.todo!("Write TodoMe spex")
        AppReset.click_checkbox!(todo.title)
        Process.sleep(800)
        {:ok, context |> Map.put(:uuid, todo.uuid) |> Map.put(:title, todo.title)}
      end

      then_ "the TODO is done in storage", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "done"
               end)

        {:ok, context}
      end

      when_ "the checkbox is clicked again", context do
        AppReset.click_checkbox!(context.title)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "it is back to untriaged rather than stuck done", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && is_nil(todo.status)
               end)

        {:ok, context}
      end
    end

    scenario "space completes the TODO under the cursor" do
      when_ "the cursor is placed and space pressed", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Pay the electricity bill")
        TodoMe.RadixCache.TodoStore.set_cursor(todo.uuid)
        AppReset.todos()
        Keyboard.type(" ")
        Process.sleep(800)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "that TODO is done", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "done"
               end)

        {:ok, context}
      end
    end

    scenario "deleting asks first" do
      when_ "delete is pressed on the cursor's TODO", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Cancelled thing")
        TodoMe.RadixCache.TodoStore.set_cursor(todo.uuid)
        AppReset.todos()
        Keyboard.type("x")
        Process.sleep(1_000)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "a confirmation naming the TODO is showing" do
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        assert AppReset.wait_for_text?("Delete this TODO?")
        assert AppReset.wait_for_on_screen?([:confirm_delete_no]), "the confirm is not on screen"

        # The list row draws the title too, so only a second copy is the
        # confirm's; shut, it reads "(no TODO selected)" (QA B-367).
        assert AppReset.wait_for_text_count?("Cancelled thing", 2),
               "the confirm does not name Cancelled thing"

        :ok
      end

      when_ "Keep is chosen", context do
        Probes.click_element("confirm_delete_no")
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the TODO is still there", context do
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid))
        {:ok, context}
      end

      when_ "delete is pressed again and confirmed", context do
        Keyboard.type("x")
        Process.sleep(1_000)
        Probes.click_element("confirm_delete_yes")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the TODO is gone from the collection", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end)

        # Asserted on the collection rather than the screen: the details pane
        # legitimately still names the TODO for a moment while it reports that
        # it has gone.
        refute Enum.any?(AppReset.todos().visible, &(&1.uuid == context.uuid))
        {:ok, context}
      end
    end
  end
end
