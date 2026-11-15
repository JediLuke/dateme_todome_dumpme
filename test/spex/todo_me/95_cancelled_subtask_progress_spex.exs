defmodule TodoMe.CancelledSubtaskProgressSpex do
  @moduledoc """
  A cancelled subtask is no work left, so the parent's progress leaves it
  out: the list pill and the pane's "Subtasks  N of M done" header both count
  only the children that aren't cancelled, and a parent whose children are
  all cancelled wears no pill.

  From QA Q-029 (answered option 1), built as B-167: before it, cancelling
  one of two children left the parent at "1 of 2 done" for ever.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @parent "Plan the cobalt expedition"
  @keep "keep the cobalt crate"
  @drop "drop the cobalt crate"
  @cancelled_index 4

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Cancelled subtasks leave the progress",
    description: "cancelling a child through its pane drops it from the pill and the header",
    tags: [:subtasks, :status] do
    scenario "cancel one of two children, then complete the other" do
      given_ "a parent with two open subtasks", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(parent.uuid, @keep)
        keep = await_child!(parent.uuid, @keep)
        TodoStore.add_subtask(parent.uuid, @drop)
        drop = await_child!(parent.uuid, @drop)

        assert shown?("0/2"), "the parent's pill doesn't read 0/2: #{inspect(texts())}"
        {:ok, Map.merge(context, %{parent: parent, keep: keep, drop: drop})}
      end

      when_ "one child is opened and set Cancelled from its Status dropdown", context do
        open!(@drop, context.drop.uuid)
        AppReset.choose_option!(:status_select, @cancelled_index)
        {:ok, context}
      end

      then_ "it is cancelled, and the parent's pill counts only the other", context do
        assert AppReset.wait_for_todos(&(status(&1, context.drop.uuid) == "cancelled")),
               "the Status dropdown did not cancel #{@drop}"

        assert shown?("0/1"), "the pill still counts the cancelled child: #{inspect(texts())}"
        refute "0/2" in texts()
        {:ok, context}
      end

      when_ "the parent is opened", context do
        open!(@parent, context.parent.uuid)
        {:ok, context}
      end

      then_ "its Subtasks header leaves the cancelled child out", context do
        assert shown?("Subtasks  0 of 1 done"),
               "the pane header isn't \"0 of 1 done\": #{inspect(texts())}"

        {:ok, context}
      end

      when_ "the other child's checkbox is clicked in the list", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@keep)
        {:ok, context}
      end

      then_ "the parent reads 1 of 1 done, in the pane and on its pill", context do
        assert AppReset.wait_for_todos(&(status(&1, context.keep.uuid) == "done")),
               "the checkbox did not complete #{@keep}"

        assert shown?("Subtasks  1 of 1 done"),
               "the pane header isn't \"1 of 1 done\": #{inspect(texts())}"

        assert shown?("1/1"), "the pill isn't 1/1: #{inspect(texts())}"
        {:ok, context}
      end
    end

    scenario "a parent whose children are all cancelled wears no pill" do
      given_ "a parent with one open subtask", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        TodoStore.add_subtask(parent.uuid, @drop)
        drop = await_child!(parent.uuid, @drop)
        assert shown?("0/1"), "the parent's pill doesn't read 0/1: #{inspect(texts())}"
        {:ok, Map.merge(context, %{parent: parent, drop: drop})}
      end

      when_ "the child is set Cancelled from its Status dropdown", context do
        open!(@drop, context.drop.uuid)
        AppReset.choose_option!(:status_select, @cancelled_index)

        assert AppReset.wait_for_todos(&(status(&1, context.drop.uuid) == "cancelled")),
               "the Status dropdown did not cancel #{@drop}"

        {:ok, context}
      end

      then_ "the pill is gone, and the parent's header reads plain \"Subtasks\"", context do
        assert wait_until(fn -> not Enum.any?(texts(), &(&1 =~ ~r/^\d+\/\d+$/)) end),
               "a pill is still drawn: #{inspect(texts())}"

        open!(@parent, context.parent.uuid)
        assert shown?("Subtasks"), "the header isn't plain \"Subtasks\": #{inspect(texts())}"
        refute Enum.any?(texts(), &String.starts_with?(&1, "Subtasks  "))
        {:ok, context}
      end
    end
  end

  defp open!(title, uuid) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking #{title} did not open it"

    Process.sleep(400)
  end

  defp await_child!(parent_uuid, title) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, fn todo ->
               todo.title == title and
                 Enum.any?(
                   todo.links || [],
                   &(&1.kind == "subtask_of" and &1.uuid == parent_uuid)
                 )
             end)
           end),
           "#{title} was never created under #{parent_uuid}"

    Enum.find(AppReset.todos().all, &(&1.title == title))
  end

  defp status(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> todo.status
    end
  end

  defp texts, do: ScenicMcp.Query.rendered_text_list()

  # A whole drawn string, not a substring: "0/1" is inside plenty of others.
  defp shown?(text), do: wait_until(fn -> text in texts() end)

  defp wait_until(fun, timeout_ms \\ 3_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    poll(fun, deadline)
  end

  defp poll(fun, deadline) do
    cond do
      fun.() -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> Process.sleep(50) && poll(fun, deadline)
    end
  end
end
