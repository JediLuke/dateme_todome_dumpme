defmodule TodoMe.DoubleClickDropdownOptionSpex do
  @moduledoc """
  A double-click on a dropdown option picks it and does nothing else.

  From QA B-155 (shift 20261014-160001): the first press picked the option
  and closed the list; the second press of the same double-click landed on
  whatever the vanished list had covered. Under the toolbar's Sort list
  that is a TODO row, which opened in the details pane; under the details
  pane's Status list it is the Due picker, whose calendar opened.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.AppReset

  @dated "Pay the electricity bill"
  @other "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-clicked dropdown option is one pick",
    description: "the second press of the double-click does not reach what the list covered",
    tags: [:sort, :details, :mouse] do
    scenario "the toolbar's Sort list, over the TODO rows" do
      given_ "the bare list, sorted Title A-Z", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        assert TodoStore.sync().sort == :title_asc
        assert is_nil(ViewStore.sync().selected_uuid)
        {:ok, context}
      end

      when_ "Sort is opened and \"Newest first\" double-clicked", context do
        # Row 4 since B-174 put "Due date (soonest)" at row 3.
        double_click_option!(:sort_select, 4)
        {:ok, context}
      end

      then_ "the sort changed, and no TODO opened", context do
        assert AppReset.wait_for_todos(&(&1.sort == :date_newest)),
               "the double-clicked option was not picked"

        Process.sleep(600)

        assert is_nil(ViewStore.sync().selected_uuid),
               "the second press opened a TODO under the list: #{inspect(view_summary())}"

        {:ok, context}
      end
    end

    scenario "the details pane's Status list, over the Due picker" do
      given_ "a dated TODO open in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(300)
        todo = AppReset.todo!(@dated)
        AppReset.click_todo!(@dated)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"
        Process.sleep(400)
        {:ok, Map.put(context, :todo, todo)}
      end

      when_ "Status is opened and \"In progress\" double-clicked", context do
        double_click_option!(:status_select, 1)
        {:ok, context}
      end

      then_ "the status changed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.uuid == context.todo.uuid and &1.status == "in_progress")
                 )
               end),
               "the double-clicked status was not set"

        {:ok, context}
      end

      when_ "another TODO's row is clicked, well after the double-click", context do
        Process.sleep(600)
        AppReset.click_todo!(@other)
        {:ok, context}
      end

      then_ "that TODO opens at once: no calendar was left open to eat the click", context do
        other = AppReset.todo!(@other)

        assert AppReset.wait_for_view(&(&1.selected_uuid == other.uuid)),
               "the row click was swallowed: the second press had opened the Due calendar " <>
                 "#{inspect(view_summary())}"

        {:ok, context}
      end
    end
  end

  # Opens `dropdown_id` and presses option `index` (counted down from the
  # control) twice, 60 ms apart: a person's double-click. The press goes 10px
  # above the option's middle: the pane's "In progress" row covers the Due
  # picker's lower half only (picker 320-352, option 337-369 at 1680x1005).
  defp double_click_option!(dropdown_id, index) do
    {x, y} = AppReset.open_option_point!(dropdown_id, index)
    y = y - 10
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
  end

  defp view_summary do
    Map.take(ViewStore.sync(), [:dialog, :focus, :selected_uuid])
  end
end
