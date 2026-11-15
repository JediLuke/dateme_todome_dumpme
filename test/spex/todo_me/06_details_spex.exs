defmodule TodoMe.DetailsSpex do
  @moduledoc "Opening a TODO splits the view; Escape closes it."
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Details", description: "the split view opens and closes", tags: [:details] do
    scenario "opening with the keyboard" do
      when_ "the cursor is moved and enter pressed", context do
        Keyboard.type("j")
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

        assert AppReset.wait_for_text?(open.title)
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_text?("History")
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
        assert AppReset.wait_for_no_text?("History")
        :ok
      end
    end

    scenario "closing with the X button" do
      when_ "the corner X is clicked", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Water the plants")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Probes.click_element("close_details")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "nothing is open and the list is full width again" do
        assert AppReset.wait_for_view(fn view -> is_nil(view.selected_uuid) end)
        assert AppReset.wait_for_no_text?("History")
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

      # QA B-013: the Status control sat 8px left of its label, the date
      # pickers and the buttons, the pane's one ragged edge.
      then_ "the Status control lines up with the pane's left edge", context do
        {status_x, _y} = AppReset.element_origin!(:status_select)
        {complete_x, _y} = AppReset.element_origin!(:complete_todo)

        assert round(status_x) == round(complete_x),
               "Status starts at x #{status_x}, the pane's edge (Complete) at #{complete_x}"

        {:ok, context}
      end
    end
  end
end
