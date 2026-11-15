defmodule TodoMe.PanePressGuardSpex do
  @moduledoc """
  A press inside the details pane that would open another TODO (a
  description link, a Subtasks row, a "Linked from" name, "↳ parent") is
  refused while the pane holds a half-typed subtask, and the refusal leaves
  the list's highlight where it was, as a refused row click does.

  From QA B-219 (shift 20261015-145001): the pane refused the open and said
  so, but moved the list cursor onto the link's target first, so the
  highlight and the open pane named different TODOs, which Q-033 forbids.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @refused "Unable to switch TODO: editing in progress"
  @source "Write TodoMe spex"
  @target "Plan the cobalt expedition"
  @child "a child of the spex TODO"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Refused presses in the pane",
    description: "a link or subtask row pressed mid-draft moves nothing",
    tags: [:details, :links, :subtasks, :draft] do
    scenario "a description link pressed with a half-typed subtask" do
      given_ "a TODO whose description links another, opened, a subtask half typed",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        source = AppReset.todo!(@source)
        target = AppReset.todo!(@target)

        # Setup, not the gesture under test: spex 107 drives the `[[` picker.
        TodoStore.update_todo(source.uuid, %{
          description: "see [#{@target}](memex://#{target.uuid})"
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ target.uuid))
               end),
               "the description was never saved"

        open_and_half_type!(source)
        {:ok, Map.merge(context, %{source: source, target: target})}
      end

      when_ "the link is pressed", context do
        AppReset.click_element_at!(inspect({:description_link, context.target.uuid}))
        {:ok, context}
      end

      then_ "the switch is refused and the highlight stays on the open TODO", context do
        assert_refused_in_place!(context.source, context.target)
        {:ok, context}
      end

      when_ "typing goes on", context do
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the draft, typing after the refusal included, is filed under the open TODO",
            context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "half typedZ"))
               end),
               "the draft was not filed after the refused press"

        {:ok, context}
      end
    end

    scenario "a Subtasks row pressed with a half-typed subtask" do
      given_ "a TODO with a subtask, opened, a new subtask half typed", context do
        AppReset.reset!()
        AppReset.reset_view!()
        source = AppReset.todo!(@source)

        # Setup, not the gesture under test: spex 29 drives the subtask field.
        TodoStore.add_subtask(source.uuid, @child)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child))
               end),
               "the child was never created"

        child = Enum.find(AppReset.todos().all, &(&1.title == @child))
        open_and_half_type!(source)
        {:ok, Map.merge(context, %{source: source, child: child})}
      end

      when_ "the child's row in the Subtasks section is pressed", context do
        AppReset.click_element_at!(inspect({:subtask_open, context.child.uuid}))
        {:ok, context}
      end

      then_ "the switch is refused and the highlight stays on the open TODO", context do
        assert_refused_in_place!(context.source, context.child)
        {:ok, context}
      end
    end

    scenario "a similar title in the New TODO dialog pressed with a half-typed subtask" do
      given_ "a search showing one TODO, opened, a subtask half typed", context do
        AppReset.reset!()
        AppReset.reset_view!()
        source = AppReset.todo!(@source)
        # Setup, not the gesture under test: spex 04 drives the search bar.
        TodoStore.set_search("spex")
        assert AppReset.wait_for_todos(&(&1.search == "spex" and length(&1.visible) == 1))
        open_and_half_type!(source)
        {:ok, Map.merge(context, %{source: source, other: AppReset.todo!("Water the plants")})}
      end

      when_ "New TODO is pressed, a hidden TODO's title typed, and its similar row pressed",
            context do
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        Process.sleep(400)
        Keyboard.type("Water the plants")
        assert AppReset.wait_for_on_screen?([:similar_todo_0])
        Process.sleep(300)
        AppReset.click_element_at!(:similar_todo_0)
        {:ok, context}
      end

      then_ "the switch is refused, and the search and highlight are kept", context do
        assert_refused_in_place!(context.source, context.other)
        assert AppReset.todos().search == "spex", "the refused press cleared the search"
        {:ok, context}
      end
    end
  end

  defp open_and_half_type!(todo) do
    assert AppReset.wait_for_text?(todo.title)
    Process.sleep(300)
    AppReset.click_todo!(todo.title)
    assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
    assert AppReset.wait_for_todos(&(&1.cursor == todo.uuid))
    Process.sleep(400)
    AppReset.focus_point!(subtask_field_point())
    Process.sleep(300)
    Keyboard.type("half typed")
    assert AppReset.wait_for_view(& &1.pane_unsaved?), "the half-typed subtask was not seen"
    Process.sleep(300)
  end

  defp assert_refused_in_place!(open, other) do
    assert AppReset.wait_for_view(fn view ->
             match?(%{text: @refused}, view.status_message)
           end),
           "the press was not refused"

    assert AppReset.view().selected_uuid == open.uuid
    Process.sleep(300)

    cursor = AppReset.todos().cursor

    assert cursor == open.uuid,
           "the refused press moved the list highlight to " <>
             if(cursor == other.uuid, do: inspect(other.title), else: inspect(cursor))
  end

  # As spex 45: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
