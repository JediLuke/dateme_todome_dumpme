defmodule TodoMe.HalfTypedSubtaskVanishedSpex do
  @moduledoc """
  A subtask half-typed in the details pane, when another client deletes the
  TODO it was for, lets go: the keyboard goes back to the list, the status
  line says what was not added, and a row press opens the next TODO.

  From QA B-401 (shift 20261018-105001): the pane said "This TODO is no
  longer here" but the parked "+ add a subtask…" field kept its text and
  the keyboard, so `n`, `/` and `j` were typed into a field nobody could
  see, and every row press was refused with "Unable to switch TODO:
  editing in progress" for a draft that was not drawn anywhere.
  """
  use SexySpex

  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @gone "Old idea"
  @next "Pay the electricity bill"
  @half "Spex 290 half"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A half-typed subtask whose TODO another client deletes",
    description: "lets the keyboard and the next row press go",
    tags: [:details, :subtasks, :memex, :status] do
    scenario "+ add a subtask… half-typed, then the TODO is deleted elsewhere" do
      given_ "#{@half} typed into #{@gone}'s + add a subtask…", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(400)
        AppReset.focus_point!(field_point(:subtask_field))
        Process.sleep(300)
        Keyboard.type(@half)

        assert AppReset.wait_for_view(&(&1.focus == :subtask and &1.pane_unsaved?)),
               "the subtask field never took the typing: #{inspect(ViewStore.sync().focus)}"

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client deletes #{@gone}", context do
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end)

        {:ok, context}
      end

      then_ "the keyboard is the list's, and the status line names the subtask", context do
        assert AppReset.wait_for_view(&(&1.focus == :list and not &1.pane_unsaved?)),
               "the vanished TODO's field kept the keyboard: " <>
                 inspect(Map.take(ViewStore.sync(), [:focus, :pane_unsaved?]))

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: text} when is_binary(text), view.status_message) and
                   view.status_message.text =~
                     ~r/^"#{@gone}" was deleted elsewhere: subtask "#{@half}" not added/
               end),
               "status: #{inspect(ViewStore.sync().status_message)}"

        {:ok, context}
      end

      then_ "a press on another row opens it", context do
        Process.sleep(300)
        next = AppReset.todo!(@next)
        AppReset.click_todo!(@next)

        assert AppReset.wait_for_view(&(&1.selected_uuid == next.uuid)),
               "the press was refused: #{inspect(ViewStore.sync().status_message)}"

        refute Enum.any?(AppReset.todos().all, &(&1.title == @half)),
               "the half-typed subtask was filed somewhere"

        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "the Status list open, then the TODO is deleted elsewhere" do
      given_ "#{@gone}'s Status list open", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:status_select])
        Process.sleep(400)
        # Opens it, and waits until its rows are drawn. A row's id outlives
        # the list (an earlier spex's open leaves it), so also see a label
        # only the open list draws: one more "Cancelled" (QA B-412).
        cancelled = Enum.count(ScenicMcp.Query.rendered_text_list(), &(&1 == "Cancelled"))
        _first_row = AppReset.open_option_point!(:status_select, 0)

        assert AppReset.wait_for_text_count?("Cancelled", cancelled + 1),
               "the Status list did not open"

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client deletes #{@gone}", context do
        MemexSeeder.delete_prefixed_as_another_client!(@gone)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end)

        {:ok, context}
      end

      then_ "one press on another row opens it", context do
        Process.sleep(400)
        next = AppReset.todo!(@next)
        AppReset.click_todo!(@next)

        assert AppReset.wait_for_view(&(&1.selected_uuid == next.uuid)),
               "the vanished TODO's list ate the press: " <>
                 inspect(ViewStore.sync().selected_uuid)

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # As spex 133: a field's registered origin is pane-local until the pane
  # has been placed once. The upper half of the field (B-220).
  defp field_point(id) do
    {x, y} = AppReset.element_origin!(id)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 8}
  end
end
