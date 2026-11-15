defmodule TodoMe.FinishedBlockerMarkedSpex do
  @moduledoc """
  The details pane's "Blocked by" line says which blockers are finished,
  so it agrees with the row and the board about whether a TODO still
  waits.

  From QA B-320 (shift 20261017-042001): ticking the blocker done took
  "waiting on 1" off the row and the card out of the Blocked column, but
  the pane still read "Blocked by Plan the cobalt expedition" as before.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @waiting "Water the plants"
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A finished blocker on the pane's Blocked by line",
    description: "it is marked done, and unmarked when reopened",
    tags: [:details, :blocked_by] do
    scenario "the blocker's checkbox is ticked with the waiting TODO open" do
      given_ "\"Water the plants\" open, blocked by the open cobalt TODO", context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        # Setup, not the gesture under test: the link.
        MemexSeeder.add_blocker_as_another_client!(@waiting, @blocker)
        AppReset.click_todo!(@waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid))
        assert AppReset.wait_for_text?(@blocker), "the pane does not name the blocker"
        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      when_ "the blocker's list checkbox is ticked", context do
        AppReset.click_checkbox!(@blocker)
        {:ok, context}
      end

      then_ "the pane marks it done; unticking takes the mark off", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.blocker.uuid and &1.status == "done"))
               end),
               "the checkbox did not complete the blocker"

        assert AppReset.view().selected_uuid == context.waiting.uuid,
               "the pane left the waiting TODO"

        assert AppReset.wait_for_text?("#{@blocker} (done)"),
               "the pane's Blocked by line doesn't say the blocker is done"

        AppReset.click_checkbox!(@blocker)
        assert AppReset.wait_for_no_text?("#{@blocker} (done)"), "reopening left the mark"
        assert AppReset.wait_for_text?(@blocker), "reopening dropped the blocker's name"
        AppReset.reset!()
        {:ok, context}
      end
    end

    # QA B-370: the blocker's own "Blocks" line named a finished waiter
    # just like one still waiting on it.
    scenario "the waiting TODO is completed with its blocker open" do
      given_ "the cobalt TODO open, blocking \"Water the plants\"", context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        # Setup, not the gesture under test: the link.
        MemexSeeder.add_blocker_as_another_client!(@waiting, @blocker)
        AppReset.click_todo!(@blocker)
        assert AppReset.wait_for_view(&(&1.selected_uuid == blocker.uuid))
        assert AppReset.wait_for_text?(@waiting), "the pane does not name the waiting TODO"
        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      when_ "the waiting TODO's checkbox is ticked and Complete anyway pressed", context do
        AppReset.click_checkbox!(@waiting)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)), "the tick did not ask"
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "the pane's Blocks line marks it done", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.waiting.uuid and &1.status == "done"))
               end),
               "Complete anyway did not complete it"

        assert AppReset.view().selected_uuid == context.blocker.uuid,
               "the pane left the blocker"

        assert AppReset.wait_for_text?("#{@waiting} (done)"),
               "the pane's Blocks line doesn't say the waiting TODO is done"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
