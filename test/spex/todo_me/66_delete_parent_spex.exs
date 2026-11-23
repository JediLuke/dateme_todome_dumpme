defmodule TodoMe.DeleteParentSpex do
  @moduledoc """
  Deleting a TODO that has subtasks asks what happens to them: **Delete all**
  takes the whole subtree, **Just this one** moves its children up to its own
  parent (or to top level) first, and Keep keeps everything.

  From INBOX U-008 item 7 (QA B-054, built as B-076 piece 3b): the old delete
  removed only the TODO and left its children pointing at a deleted parent.

  The last scenario is QA B-094 (shift 20261014-003001): after Delete all
  took a child that sorts above its parent, the cursor skipped past the row
  that followed the parent, because it kept the parent's old index.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @top "Write TodoMe spex"
  @middle "draft the delete-parent spex"
  @bottom "list the delete-parent buttons"
  @bystander "Cancelled thing"
  @parent "Plan the cobalt expedition"
  @early_child "Another cobalt errand"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Delete a parent",
    description: "the confirm offers Delete all and Just this one, and each does what it says",
    tags: [:subtasks, :delete] do
    scenario "Just this one moves the children up to the deleted TODO's parent" do
      given_ "a three-level chain", context do
        {:ok, Map.merge(context, chain!())}
      end

      when_ "the middle TODO is opened and x is pressed", context do
        open_and_ask!(@middle, context.middle.uuid)
        {:ok, context}
      end

      then_ "the confirm says it has a subtask and offers both choices", context do
        assert AppReset.wait_for_text?("It has 1 subtask."),
               "the confirm doesn't say the TODO has a subtask"

        assert AppReset.wait_for_text?("Just this one")
        assert AppReset.wait_for_text?("Delete all")

        assert AppReset.wait_for_on_screen?([
                 :confirm_delete_no,
                 :confirm_delete_one,
                 :confirm_delete_all
               ]),
               "the confirm doesn't draw Keep, Just this one and Delete all"

        # T-98: the confirm's keys were a status-bar hint; the bar draws none.
        assert AppReset.view().dialog == :confirm_delete, "the store has no confirm open"
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"

        {:ok, context}
      end

      when_ "Just this one is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_one)
        {:ok, context}
      end

      then_ "only the middle TODO is gone, and its child now hangs off the top", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.middle.uuid)) and
                   parents(todos, context.bottom.uuid) == [context.top.uuid]
               end),
               "after Just this one: #{inspect(summary(context))}"

        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.top.uuid))
        assert AppReset.wait_for_view(&is_nil(&1.dialog))

        # One subtask moved, so the status line says one, as the confirm
        # did (QA B-441).
        assert AppReset.wait_for_view(
                 &(status_text(&1) == ~s(Deleted "#{@middle}"; its subtask moved up a level))
               ),
               "the status line after Just this one: #{inspect(status_text(AppReset.view()))}"

        {:ok, context}
      end
    end

    scenario "Delete all deletes the whole subtree and nothing else" do
      given_ "a three-level chain", context do
        {:ok, Map.merge(context, chain!())}
      end

      when_ "the top TODO is opened and x is pressed", context do
        open_and_ask!(@top, context.top.uuid)

        # One child, one grandchild: the count is what Delete all takes, and
        # says so (QA Q-029, B-167).
        assert AppReset.wait_for_text?("It has 2 subtasks, counting theirs."),
               "the confirm doesn't say its count includes the grandchild"

        {:ok, context}
      end

      when_ "Enter is pressed", context do
        # Enter is the narrow answer: it must never pick "all" silently.
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "Enter deleted just the top, and its child moved to top level", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.top.uuid)) and
                   parents(todos, context.middle.uuid) == [] and
                   parents(todos, context.bottom.uuid) == [context.middle.uuid]
               end),
               "after Enter: #{inspect(summary(context))}"

        # A child and a grandchild each moved up a level: plural (QA B-441).
        assert AppReset.wait_for_view(
                 &(status_text(&1) == ~s(Deleted "#{@top}"; its subtasks moved up a level))
               ),
               "the status line after Enter: #{inspect(status_text(AppReset.view()))}"

        {:ok, context}
      end

      when_ "the middle TODO, now on top, is deleted with Delete all", context do
        open_and_ask!(@middle, context.middle.uuid)
        assert AppReset.wait_for_text?("It has 1 subtask.")
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_all)
        {:ok, context}
      end

      then_ "both are gone, and the bystander is not", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(
                   todos.all,
                   &(&1.uuid in [context.middle.uuid, context.bottom.uuid])
                 )
               end),
               "after Delete all: #{inspect(summary(context))}"

        assert Enum.any?(AppReset.todos().all, &(&1.title == @bystander))
        assert AppReset.wait_for_view(&(is_nil(&1.dialog) and is_nil(&1.selected_uuid)))
        {:ok, context}
      end
    end

    # QA Q-022: Tab and Shift+Tab move a ring across the buttons, Enter
    # presses the ringed one, so Delete all is no longer mouse-only.
    scenario "Tab rings the buttons and Enter presses the ringed one" do
      given_ "a three-level chain, the top asked about", context do
        context = Map.merge(context, chain!())
        open_and_ask!(@top, context.top.uuid)
        assert AppReset.wait_for_text?("It has 2 subtasks, counting theirs.")
        Process.sleep(300)
        {:ok, context}
      end

      when_ "Shift+Tab moves the ring to Keep and Enter is pressed", context do
        Keyboard.chord(:key_tab, [:shift])
        Process.sleep(150)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the confirm closed and nothing was deleted", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Enter on Keep left the confirm up"
        Process.sleep(300)
        uuids = Enum.map(AppReset.todos().all, & &1.uuid)

        assert Enum.all?([:top, :middle, :bottom], &(Map.fetch!(context, &1).uuid in uuids)),
               "Enter on Keep deleted something: #{inspect(summary(context))}"

        {:ok, context}
      end

      when_ "x asks again, Tab moves the ring to Delete all and Enter is pressed", context do
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "x did not ask"
        assert AppReset.wait_for_text?("It has 2 subtasks, counting theirs.")
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(150)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the whole chain is gone", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(
                   todos.all,
                   &(&1.uuid in [context.top.uuid, context.middle.uuid, context.bottom.uuid])
                 )
               end),
               "Tab, Enter did not Delete all: #{inspect(summary(context))}"

        assert Enum.any?(AppReset.todos().all, &(&1.title == @bystander))
        {:ok, context}
      end
    end

    # B-094 had the subtask sorted above its parent; since the list became a
    # tree (B-165) it is drawn under it, so the row that followed the parent
    # is the one after its subtree.
    scenario "after Delete all, the cursor is on the row that followed the parent" do
      when_ "a parent with a subtask drawn under it is asked about from the list", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        TodoStore.add_subtask(parent.uuid, @early_child)
        child = await_child!(parent.uuid, @early_child)
        assert AppReset.wait_for_text?(@early_child)
        Process.sleep(300)
        AppReset.click_todo!(@parent)
        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid))
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid))
        titles = Enum.map(AppReset.todos().visible, & &1.title)
        at = Enum.find_index(titles, &(&1 == @parent))
        follower = Enum.at(titles, at + 2)

        assert Enum.at(titles, at + 1) == @early_child,
               "the setup needs the child drawn under its parent: #{inspect(titles)}"

        Process.sleep(300)
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "x did not ask"
        assert AppReset.wait_for_text?("It has 1 subtask.")
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_all)

        {:ok, Map.merge(context, %{parent: parent, child: child, follower: follower})}
      end

      then_ "both are gone, and the cursor is on the parent's old neighbour", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid in [context.parent.uuid, context.child.uuid]))
               end)

        Process.sleep(300)
        todos = AppReset.todos()
        cursor = Enum.find(todos.visible, &(&1.uuid == todos.cursor))

        assert cursor && cursor.title == context.follower,
               "the cursor is on #{inspect(cursor && cursor.title)}, " <>
                 "not #{inspect(context.follower)}, the row after the deleted parent"

        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field.
  defp chain! do
    AppReset.reset!()
    AppReset.reset_view!()
    top = AppReset.todo!(@top)
    TodoStore.add_subtask(top.uuid, @middle)
    middle = await_child!(top.uuid, @middle)
    TodoStore.add_subtask(middle.uuid, @bottom)
    bottom = await_child!(middle.uuid, @bottom)
    %{top: top, middle: middle, bottom: bottom}
  end

  defp await_child!(parent_uuid, title) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title and parent_uuid in parents(todos, &1.uuid)))
           end),
           "#{title} was never created under #{parent_uuid}"

    Enum.find(AppReset.todos().all, &(&1.title == title))
  end

  defp open_and_ask!(title, uuid) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking #{title} did not open it"

    Process.sleep(400)
    Keyboard.chord(:key_x)
    assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "x did not ask"
  end

  # Black-box: a parent is the target of a `subtask_of` link, read off the
  # snapshot rather than through `Core`.
  defp status_text(%{status_message: %{text: text}}), do: text
  defp status_text(_view), do: nil

  defp parents(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> for %{kind: "subtask_of", uuid: parent} <- todo.links || [], do: parent
    end
  end

  defp summary(context) do
    todos = AppReset.todos()

    for key <- [:top, :middle, :bottom] do
      {key, parents(todos, Map.fetch!(context, key).uuid)}
    end
  end
end
