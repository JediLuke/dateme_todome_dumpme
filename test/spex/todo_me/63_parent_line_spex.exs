defmodule TodoMe.ParentLineSpex do
  @moduledoc """
  A subtask's details pane says whose subtask it is: a muted "↳ <parent>"
  line under the heading, and a press on it opens the parent, even when the
  filter hides the child and its list cursor is off-screen.

  From QA B-055 (Q-015, answered by INBOX U-008 piece 2; built as B-076
  piece 2): the child's pane showed nothing about a parent, so a child the
  filter hid was a dead end.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @parent "Write TodoMe spex"
  @child "draft the parent line spex"
  @detached "detach me from my parent"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The parent line",
    description: "a hidden child's pane names its parent, and a press opens it",
    tags: [:subtasks, :details] do
    scenario "from a child the filter hides back to its parent" do
      given_ "a P3 TODO with an untriaged child, under the High priority filter", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)

        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(parent.uuid, @child)

        # Black-box: the child is the one whose `subtask_of` link names the
        # parent, read off the snapshot rather than through `Core`.
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == @child and
                     Enum.any?(
                       todo.links || [],
                       &(&1.uuid == parent.uuid and &1.kind == "subtask_of")
                     )
                 end)
               end),
               "the child was never created"

        TodoStore.set_filter(:high_priority)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :high_priority and
                   Enum.any?(todos.visible, &(&1.title == @parent)) and
                   not Enum.any?(todos.visible, &(&1.title == @child))
               end),
               "the filter should show the parent and hide its child"

        child = Enum.find(AppReset.todos().all, &(&1.title == @child))
        {:ok, Map.merge(context, %{parent: parent, child: child})}
      end

      when_ "the child is opened from the parent's Subtasks section", context do
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.parent.uuid)),
               "clicking the parent's row did not open it"

        assert AppReset.wait_for_text?(@child)
        Process.sleep(300)
        {x, y} = subtask_row_point(0)
        Probes.click(x + 60, y)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.child.uuid)),
               "clicking the subtask row did not open the child"

        {:ok, context}
      end

      then_ "its pane names the parent, which the hidden list row cannot", context do
        refute Enum.any?(AppReset.todos().visible, &(&1.uuid == context.child.uuid))

        assert AppReset.wait_for_text?("↳ " <> @parent),
               "the child's pane has no \"↳ #{@parent}\" line"

        {:ok, context}
      end

      when_ "the parent line is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:open_parent)
        {:ok, context}
      end

      then_ "the parent is open, with the list cursor on it", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.parent.uuid)),
               "pressing the parent line left #{inspect(AppReset.view().selected_uuid)} open"

        assert AppReset.wait_for_todos(&(&1.cursor == context.parent.uuid)),
               "the list cursor did not follow to the parent"

        {:ok, context}
      end
    end

    # B-076 piece 4 (U-008 item 9): an × on the parent line detaches the
    # child. Only the link goes; both TODOs stay, and the child's history
    # names the old parent so it can be put back.
    scenario "the × on the parent line makes the child top-level" do
      given_ "a child of a P3 TODO, open in the details pane", context do
        AppReset.reset!()
        parent = AppReset.todo!(@parent)

        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(parent.uuid, @detached)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.visible,
                   &(&1.title == @detached and subtask_of(&1) == parent.uuid)
                 )
               end),
               "the child was never created"

        child = Enum.find(AppReset.todos().all, &(&1.title == @detached))
        AppReset.click_todo!(@detached)

        assert AppReset.wait_for_view(&(&1.selected_uuid == child.uuid)),
               "clicking the child's row did not open it"

        assert AppReset.wait_for_text?("↳ " <> @parent),
               "the child's pane has no \"↳ #{@parent}\" line"

        {:ok, Map.merge(context, %{parent: parent, child: child})}
      end

      when_ "the × on its parent line is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:detach_parent)
        {:ok, context}
      end

      then_ "storage holds both TODOs, the child with no parent and a history line naming the old one",
            context do
        assert AppReset.wait_for_todos(fn todos ->
                 child = Enum.find(todos.all, &(&1.uuid == context.child.uuid))
                 child != nil and subtask_of(child) == nil
               end),
               "the child still names a parent: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.child.uuid)).links)

        all = AppReset.todos().all
        assert Enum.any?(all, &(&1.uuid == context.parent.uuid)), "the parent is gone"
        child = Enum.find(all, &(&1.uuid == context.child.uuid))

        assert Enum.any?(history_logs(child), &(&1 =~ "Parent:" and &1 =~ context.parent.uuid)),
               "no history line names the old parent: #{inspect(history_logs(child))}"

        {:ok, context}
      end

      then_ "the pane stays on the child, which no longer shows a parent line", context do
        assert AppReset.view().selected_uuid == context.child.uuid

        assert AppReset.wait_for_no_text?("↳ " <> @parent),
               "the \"↳ #{@parent}\" line is still drawn"

        {:ok, context}
      end
    end
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], &(&1.kind == "subtask_of" && &1.uuid))
  end

  defp history_logs(todo) do
    todo.history
    |> List.wrap()
    |> Enum.map(fn
      entry when is_map(entry) -> Map.get(entry, :log) || Map.get(entry, "log") || ""
      entry -> to_string(entry)
    end)
  end

  # The first subtask row's checkbox centre, as spex 29 computes it: the
  # details pane is the right half of the content area, the section top is
  # `pane_height - 330`, rows are 26px.
  defp subtask_row_point(index) do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    pane_left = w / 2
    pane_height = h - 108 - 26
    top = pane_height - 330 + 10

    {pane_left + 24 + 7, 108 + top + index * 26 + 13}
  end
end
