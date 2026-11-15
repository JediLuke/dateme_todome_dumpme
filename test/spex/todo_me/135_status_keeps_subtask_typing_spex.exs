defmodule TodoMe.StatusKeepsSubtaskTypingSpex do
  @moduledoc """
  A half-typed subtask keeps the keyboard through the details pane's own
  Status list and the confirm it can open: the press on the list, or on
  Complete, blurs the field, and the field gets it back once the list or
  the confirm has gone.

  From QA B-230: Status → Done, Esc on "Complete this TODO?", then typing
  " now" sent the space to the list and `n` opened New TODO, whose title
  took "ow" and whose Enter created a stray TODO "ow".
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @top "Write TodoMe spex"
  @child "draft the status spex"
  @moved "Read Widgex guide"
  @target "Plan the cobalt expedition"
  # Untriaged, In progress, Blocked, Done, Cancelled
  @in_progress_index 1
  @done_index 3

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A half-typed subtask keeps the keyboard through the pane's Status list",
    description: "a Status pick, and a confirm it opens, hand the keyboard back",
    tags: [:subtasks, :focus] do
    scenario "Done asks; after Esc, typing goes on in the subtask field" do
      given_ "a Blocked parent open in the pane, \"Read\" typed as a subtask", context do
        {:ok, Map.merge(context, draft!("Read"))}
      end

      when_ "Done is chosen from Status, the confirm Esc'd, then \" now\" typed and Enter",
            context do
        AppReset.choose_option!(:status_select, @done_index)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)), "Done did not ask"
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Esc did not cancel"
        Process.sleep(400)
        Keyboard.type(" now")
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask \"Read now\" is filed, and nothing else was made", context do
        assert_filed!(context, "Read now", "blocked")
        {:ok, context}
      end
    end

    scenario "a pick that asks nothing hands the keyboard straight back" do
      given_ "the parent open in the pane, \"Plan\" typed as a subtask", context do
        {:ok, Map.merge(context, draft!("Plan"))}
      end

      when_ "In progress is chosen from Status, then \" next\" typed and Enter", context do
        AppReset.choose_option!(:status_select, @in_progress_index)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.uuid == context.top.uuid and &1.status == "in_progress")
                 )
               end),
               "In progress was never written"

        Process.sleep(400)
        Keyboard.type(" next")
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask \"Plan next\" is filed, and nothing else was made", context do
        assert_filed!(context, "Plan next", "in_progress")
        {:ok, context}
      end
    end

    scenario "the pane's Complete asks; after Cancel, typing goes on in the subtask field" do
      given_ "the parent open in the pane, \"Ship\" typed as a subtask", context do
        {:ok, Map.merge(context, draft!("Ship"))}
      end

      when_ "Complete is pressed, then Cancel, then \" it\" typed and Enter", context do
        AppReset.click_element_at!(:complete_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)), "Complete did not ask"
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_no)
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        Process.sleep(700)
        Keyboard.type(" it")
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask \"Ship it\" is filed, and nothing else was made", context do
        assert_filed!(context, "Ship it", "blocked")
        {:ok, context}
      end
    end
  end

  spex "A make subtask of… query keeps the keyboard through the pane's Status list",
    description: "a Status pick hands the keyboard back to the query, whose Enter then picks",
    tags: [:subtasks, :focus] do
    scenario "In progress chosen, then typing goes on in make subtask of…" do
      given_ "Read Widgex guide open in the pane, \"cob\" typed in make subtask of…",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!(@moved)
        target = AppReset.todo!(@target)
        assert AppReset.wait_for_text?(@moved)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(400)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("cob")

        assert AppReset.wait_for_text?("Make subtask of — click"),
               "typing \"cob\" into make subtask of… listed no TODOs"

        assert AppReset.wait_for_view(&(&1.focus == :parent_pick))
        Process.sleep(200)
        {:ok, Map.merge(context, %{todo: todo, target: target})}
      end

      when_ "In progress is chosen from Status, then \"a\" typed and Enter", context do
        AppReset.choose_option!(:status_select, @in_progress_index)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.uuid == context.todo.uuid and &1.status == "in_progress")
                 )
               end),
               "In progress was never written"

        Process.sleep(400)
        Keyboard.type("a")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is moved under the cobalt expedition, and no dialog opened", context do
        assert AppReset.wait_for_todos(fn todos ->
                 moved = Enum.find(todos.all, &(&1.uuid == context.todo.uuid))
                 moved != nil and parent_uuid(moved) == context.target.uuid
               end),
               "Enter after \"a\" did not move it; focus #{inspect(AppReset.view().focus)}"

        assert AppReset.view().dialog == nil
        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field's
  # adds, spex 97 the Status list's confirm.
  defp draft!(text) do
    AppReset.reset!()
    AppReset.reset_view!()
    top = AppReset.todo!(@top)
    TodoStore.set_status(top.uuid, "blocked")
    TodoStore.add_subtask(top.uuid, @child)

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == @child)) and
               Enum.any?(todos.all, &(&1.uuid == top.uuid and &1.status == "blocked"))
           end),
           "the fixture parent was never set up"

    assert AppReset.wait_for_text?(@top)
    Process.sleep(300)
    AppReset.click_todo!(@top)
    assert AppReset.wait_for_view(&(&1.selected_uuid == top.uuid))
    Process.sleep(400)
    AppReset.focus_point!(subtask_field_point())
    Process.sleep(300)
    Keyboard.type(text)

    assert AppReset.wait_for_view(&(&1.focus == :subtask and &1.pane_unsaved?)),
           "the subtask field never took \"#{text}\""

    Process.sleep(200)
    %{top: top, count: length(AppReset.todos().all)}
  end

  defp assert_filed!(context, title, status) do
    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == title)) end),
           "no subtask #{inspect(title)}; titles: #{inspect(Enum.map(AppReset.todos().all, & &1.title))}"

    Process.sleep(300)
    all = AppReset.todos().all
    added = Enum.find(all, &(&1.title == title))

    assert length(all) == context.count + 1,
           "expected one new TODO, got: #{inspect(Enum.map(all, & &1.title))}"

    assert parent_uuid(added) == context.top.uuid, "#{inspect(title)} is not under #{@top}"
    assert Enum.find(all, &(&1.uuid == context.top.uuid)).status == status
    assert AppReset.view().dialog == nil, "a dialog is open: #{inspect(AppReset.view().dialog)}"
  end

  # As spex 104.
  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  # As spex 102: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 8}
  end
end
