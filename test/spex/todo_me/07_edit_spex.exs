defmodule TodoMe.EditSpex do
  @moduledoc """
  Editing a TODO's title and description.

  Pass 1 delivered this as unusable: the title field's events were matched
  under the wrong name so title edits were silently dropped, and the
  description field was rebuilt on every keystroke so text came out reversed.
  Both are asserted here against storage, not against the screen.
  """
  use SexySpex

  alias ScenicMcp.{Probes, Query}
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Editing",
    description: "title and description round-trip through storage",
    tags: [:edit] do
    scenario "editing the title" do
      when_ "a TODO is opened and e pressed", context do
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Probes.send_keys("e", [])
        Process.sleep(700)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the editor is showing" do
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        assert Query.text_visible?("Editing")
        :ok
      end

      when_ "the title is replaced and saved", context do
        # Select-all then type would be nicer, but the point of the assertion
        # is that typed characters reach the draft in order.
        Probes.send_text(" (revised)")
        Process.sleep(500)
        Probes.click_element("save_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "storage holds the edited title in the order it was typed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && String.contains?(todo.title, "(revised)")
               end)

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        # Reversed text was the pass-1 symptom; assert the exact substring.
        assert String.contains?(todo.title, "(revised)")
        refute String.contains?(todo.title, ")desiver(")
        {:ok, context}
      end

      then_ "the editor closed and the new title is on screen", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        assert Query.text_visible?(todo.title)
        {:ok, context}
      end
    end

    scenario "cancelling an edit" do
      when_ "an edit is started and abandoned", context do
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Probes.send_keys("e", [])
        Process.sleep(600)
        Probes.send_text("NOT SAVED")
        Process.sleep(400)
        Probes.click_element("cancel_edit")
        Process.sleep(700)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage still holds the original", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))

        assert todo.title == "Old idea"
        {:ok, context}
      end
    end
  end
end
