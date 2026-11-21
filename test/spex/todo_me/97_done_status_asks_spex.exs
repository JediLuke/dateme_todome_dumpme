defmodule TodoMe.DoneStatusAsksSpex do
  @moduledoc """
  Setting a parent's status to Done some other way than "complete" asks the
  same question completing does, when it still has open subtasks: the details
  pane's Status dropdown, the board's `>`, and a card dragged into Done. Cancel
  (or Esc) leaves the old status, and the card in its old column.

  From QA Q-023 (answered option 1), finishing INBOX U-008 item 6's rule:
  it is about finishing a parent, not about which control did it.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @top "Write TodoMe spex"
  @child "draft the done-status spex"
  # Untriaged, In progress, Blocked, Done, Cancelled
  @done_index 3

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Done by status asks too",
    description: "the Status dropdown, the board's > and a drop into Done ask like Complete",
    tags: [:subtasks, :complete] do
    scenario "the details pane's Status dropdown asks; Cancel keeps the old status" do
      given_ "a parent In progress with one open subtask, open in the pane", context do
        context = Map.merge(context, parent!("in_progress"))
        assert AppReset.wait_for_text?(@top)
        Process.sleep(300)
        AppReset.click_todo!(@top)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.top.uuid))
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Done is chosen from its Status dropdown", context do
        AppReset.choose_option!(:status_select, @done_index)
        {:ok, context}
      end

      then_ "the confirm asks, and nothing has changed yet", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "choosing Done on a parent with an open subtask did not ask"

        assert AppReset.wait_for_text?("It has 1 open subtask.")
        assert statuses(context) == {"in_progress", :open}
        {:ok, context}
      end

      when_ "Cancel is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_no)
        {:ok, context}
      end

      then_ "the parent is still In progress", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        Process.sleep(300)
        assert statuses(context) == {"in_progress", :open}
        {:ok, context}
      end

      when_ "Done is chosen again, then Just this one", context do
        Process.sleep(300)
        AppReset.choose_option!(:status_select, @done_index)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "only the parent is done", context do
        assert AppReset.wait_for_todos(fn _todos -> statuses(context) == {"done", :open} end),
               "after Just this one: #{inspect(statuses(context))}"

        {:ok, context}
      end
    end

    scenario "the board's > into Done asks; Esc keeps it Blocked, Complete all finishes both" do
      given_ "a Blocked parent with one open subtask, the cursor on its card", context do
        context = Map.merge(context, parent!("blocked"))
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        press_card!(context.top.uuid, 2)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.top.uuid))
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid)), "Esc did not close the pane"
        assert AppReset.todos().cursor == context.top.uuid
        Process.sleep(300)
        {:ok, context}
      end

      when_ "> is typed", context do
        Keyboard.type(">")
        {:ok, context}
      end

      then_ "the confirm asks, and the card has not moved", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "> into Done on a parent with an open subtask did not ask"

        assert statuses(context) == {"blocked", :open}
        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "it is still Blocked, in the Blocked column", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Esc did not cancel"
        Process.sleep(300)
        assert statuses(context) == {"blocked", :open}
        assert column_of(context.top.uuid) == :blocked
        {:ok, context}
      end

      when_ "> is typed again, then Complete all", context do
        Process.sleep(300)
        Keyboard.type(">")
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_all)
        {:ok, context}
      end

      then_ "both are done", context do
        assert AppReset.wait_for_todos(fn _todos -> statuses(context) == {"done", "done"} end),
               "after Complete all: #{inspect(statuses(context))}"

        {:ok, context}
      end
    end

    scenario "a card dragged into Done asks; Cancel leaves it in its old column" do
      given_ "a Blocked parent with one open subtask, on the board", context do
        context = Map.merge(context, parent!("blocked"))
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        {:ok, context}
      end

      when_ "its card is dragged into the Done column", context do
        drag_card!(context.top.uuid, 2, 3)
        {:ok, context}
      end

      then_ "the confirm asks, and nothing has changed yet", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "a drop into Done on a parent with an open subtask did not ask"

        assert statuses(context) == {"blocked", :open}
        {:ok, context}
      end

      when_ "Cancel is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_no)
        {:ok, context}
      end

      then_ "the card is still Blocked, in the Blocked column", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        Process.sleep(300)
        assert statuses(context) == {"blocked", :open}
        assert column_of(context.top.uuid) == :blocked
        {:ok, context}
      end

      when_ "it is dragged into Done again, then Just this one", context do
        Process.sleep(300)
        drag_card!(context.top.uuid, 2, 3)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "the parent is done and in the Done column; the subtask is still open", context do
        assert AppReset.wait_for_todos(fn _todos -> statuses(context) == {"done", :open} end),
               "after Just this one: #{inspect(statuses(context))}"

        assert column_of(context.top.uuid) == :done
        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field and
  # spex 08 the Status dropdown.
  defp parent!(status) do
    AppReset.reset!()
    AppReset.reset_view!()
    top = AppReset.todo!(@top)
    TodoStore.set_status(top.uuid, status)
    TodoStore.add_subtask(top.uuid, @child)

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == @child)) and
               Enum.any?(todos.all, &(&1.uuid == top.uuid and &1.status == status))
           end),
           "the fixture parent was never set up"

    child = Enum.find(AppReset.todos().all, &(&1.title == @child))
    %{top: top, child: child}
  end

  # The parent's status, and the subtask's as "done" or `:open`, so the
  # checks don't depend on which open status a subtask is created with.
  defp statuses(context) do
    all = AppReset.todos().all
    status = fn uuid -> Enum.find(all, &(&1.uuid == uuid)).status end
    child = if status.(context.child.uuid) == "done", do: "done", else: :open
    {status.(context.top.uuid), child}
  end

  defp column_of(uuid) do
    Enum.find_value(AppReset.todos().board, fn {key, _title, items} ->
      if Enum.any?(items, &(&1.uuid == uuid)), do: key
    end)
  end

  defp press_card!(uuid, column) do
    {x, y} = card_point!(uuid, column)
    ScenicMcp.Tools.handle_mouse_down(%{"x" => x, "y" => y})
    Process.sleep(80)
    ScenicMcp.Tools.handle_mouse_up(%{"x" => x, "y" => y})
    Process.sleep(500)
  end

  # Spex 22's drag: press, move through the space between, release.
  defp drag_card!(uuid, from_column, to_column) do
    {from_x, from_y} = card_point!(uuid, from_column)
    {to_x, to_y} = column_centre(to_column)

    ScenicMcp.Tools.handle_mouse_down(%{"x" => from_x, "y" => from_y})
    Process.sleep(150)

    for step <- 1..5 do
      t = step / 5
      Probes.send_mouse_move(from_x + (to_x - from_x) * t, from_y + (to_y - from_y) * t)
      Process.sleep(60)
    end

    ScenicMcp.Tools.handle_mouse_up(%{"x" => to_x, "y" => to_y})
    Process.sleep(500)
  end

  # Spex 22's geometry: five columns under the band (52; no title bar since T-95 part 2).
  defp board_geometry do
    {:ok, %Scenic.ViewPort{size: {width, height}}} = Scenic.ViewPort.info(:main_viewport)
    top = 52
    {width, top, height - top - 26}
  end

  defp column_centre(index) do
    {width, top, height} = board_geometry()
    column_width = width / 5
    {index * column_width + column_width / 2, top + height / 2}
  end

  defp card_point!(uuid, column) do
    {width, top, _height} = board_geometry()
    {column * (width / 5) + width / 5 / 2, top + card_top!(uuid) + 32}
  end

  defp card_top!(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = Map.get(e, "raw_id") || Map.get(e, :raw_id)
        id == {:todo_card, uuid} or id == inspect({:todo_card, uuid})
      end) || raise "no card with uuid #{uuid} in the semantic table"

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    Map.get(bounds, "top") || Map.get(bounds, :top)
  end
end
