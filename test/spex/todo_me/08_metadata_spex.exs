defmodule TodoMe.MetadataSpex do
  @moduledoc """
  Status and priority save the moment they change — no Save button.

  Opening a dropdown here is also the regression test for the crash that made
  the pass-1 details pane unusable: `LukesDropDown` casts `{:focus, id}` to its
  parent, and a parent without that clause dies on the first click.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Metadata", description: "immediate saves from the details pane", tags: [:metadata] do
    scenario "changing status from the dropdown" do
      when_ "a TODO is opened and the status dropdown clicked", context do
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        Process.sleep(700)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the details pane is showing that TODO", context do
        # "Old idea" is also its list row and "Status" any pane's label, so
        # the text alone can't tell this pane from none (QA B-124).
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.uuid end),
               "the row click didn't open Old idea"

        assert AppReset.wait_for_text?("Status")
        {:ok, context}
      end

      when_ "In progress is chosen", context do
        # Untriaged, In progress, Blocked, Done, Cancelled
        AppReset.choose_option!(:status_select, 1)
        {:ok, context}
      end

      then_ "the status is saved without any further action", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "in_progress"
               end)

        {:ok, context}
      end

      then_ "the board would now place it in that column", context do
        board = AppReset.todos().board

        {_key, _title, in_progress} =
          Enum.find(board, fn {key, _t, _i} -> key == :in_progress end)

        assert Enum.any?(in_progress, &(&1.uuid == context.uuid))
        {:ok, context}
      end
    end

    scenario "changing priority from the dropdown" do
      when_ "a TODO is opened and the priority dropdown used", context do
        # Each scenario starts with a fresh context, so the TODO is found
        # again rather than carried over from the scenario above.
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        Process.sleep(700)
        # No priority, P1, P2, P3, P5, P8, P13, P21, P34, P55, P89
        AppReset.choose_option!(:priority_select, 1)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the new priority is stored", context do
        uuid = context.uuid

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == uuid))
                 todo && priority_of(todo) == 1
               end)

        {:ok, context}
      end
    end

    # B-049: the first option of each list is the nil value, and the pane used
    # to drop any pick whose value was nil.
    scenario "setting a TODO back to Untriaged and No priority" do
      when_ "a blocked P8 TODO is opened and Untriaged chosen", context do
        todo = AppReset.todo!("Read Widgex guide")
        assert todo.status == "blocked"
        assert priority_of(todo) == 8
        AppReset.click_todo!(todo.title)
        Process.sleep(700)
        AppReset.choose_option!(:status_select, 0)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the status is cleared to untriaged", context do
        uuid = context.uuid

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == uuid))
                 todo && todo.status == nil
               end)

        {:ok, context}
      end

      when_ "No priority is chosen", context do
        Process.sleep(300)
        AppReset.choose_option!(:priority_select, 0)
        {:ok, context}
      end

      then_ "the priority is cleared", context do
        uuid = context.uuid

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == uuid))
                 todo && priority_of(todo) == nil
               end)

        {:ok, context}
      end
    end

    # B-050 (Q-012): the column is the status. A migrated memex keeps the old
    # meta["status"] beside it, and the card used to fall back to it once the
    # column was cleared, so an un-completed TODO stayed ticked "Done".
    scenario "a migrated Done TODO set back to Untriaged loses its Done pill" do
      given_ "Shipped it is done in the column and in legacy meta", context do
        AppReset.reset!()
        uuid = MemexSeeder.plant_legacy_status!("Shipped it", "done")
        assert AppReset.wait_for_text?("Done"), "the done card shows no Done pill to begin with"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "it is opened and Untriaged chosen from Status", context do
        AppReset.click_todo!("Shipped it")
        Process.sleep(700)
        AppReset.choose_option!(:status_select, 0)
        {:ok, context}
      end

      then_ "the column is cleared and nothing on screen still says Done", context do
        uuid = context.uuid

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == uuid))
                 todo && todo.status == nil
               end),
               "Untriaged did not clear the status column"

        # The History timeline rightly says "Status: Done → Untriaged".
        assert AppReset.wait_for_no_text_outside_history?("Done"),
               "the card still says Done after Untriaged (legacy meta fallback)"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # Priority is read out of the TidBit's meta here rather than through
  # TodoMe.Core: spex see only what any other memex client would see.
  defp priority_of(%{meta: [meta | _rest]}) when is_map(meta), do: Map.get(meta, "priority")
  defp priority_of(_todo), do: nil
end
