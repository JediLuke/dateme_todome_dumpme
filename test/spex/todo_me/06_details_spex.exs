defmodule TodoMe.DetailsSpex do
  @moduledoc "Opening a TODO splits the view; Escape closes it."
  use SexySpex

  alias ScenicMcp.{Probes, Query}
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Details", description: "the split view opens and closes", tags: [:details] do
    scenario "opening with the keyboard" do
      when_ "the cursor is moved and enter pressed", context do
        Probes.send_keys("j", [])
        Process.sleep(200)
        Probes.send_keys("enter", [])
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the view store has the cursor's TODO open" do
        view = AppReset.wait_for_view(fn view -> view.selected_uuid && view end)
        assert view
        todos = AppReset.todos()
        assert view.selected_uuid == todos.cursor
        :ok
      end

      then_ "the details pane shows that TODO's own fields" do
        todos = AppReset.todos()
        open = Enum.find(todos.all, &(&1.uuid == todos.cursor))

        assert Query.text_visible?(open.title)
        assert Query.text_visible?("Description")
        assert Query.text_visible?("History")
        :ok
      end
    end

    scenario "closing with escape" do
      when_ "escape is pressed", context do
        Probes.send_keys("escape", [])
        Process.sleep(600)
        {:ok, context}
      end

      then_ "nothing is open and the list is full width again" do
        assert AppReset.wait_for_view(fn view -> is_nil(view.selected_uuid) end)
        refute Query.text_visible?("History")
        :ok
      end
    end

    scenario "opening by clicking a card" do
      when_ "a card is clicked", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Water the plants")
        AppReset.click_todo!(todo.title)
        Process.sleep(700)
        {:ok, Map.put(context, :todo, todo)}
      end

      then_ "that TODO is open and the cursor moved to it", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.todo.uuid end)
        # A click moves the cursor too, so the keyboard carries on from where
        # the mouse left off.
        assert AppReset.todos().cursor == context.todo.uuid
        {:ok, context}
      end
    end
  end
end
