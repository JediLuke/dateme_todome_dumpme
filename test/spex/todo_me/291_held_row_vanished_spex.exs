defmodule TodoMe.HeldRowVanishedSpex do
  @moduledoc """
  A list row held in a drag, when another client deletes its TODO, lets
  go: the status line says why the row went, the release moves and opens
  nothing, and the next row press opens that row.

  From QA B-403 (shift 20261018-111001): the row went from under the
  pointer and the drag went on with nothing in hand, saying nothing: no
  outline anywhere, an edge pull still scrolling, and the release dropped
  nothing without a word. A press still waiting to become a click opened
  the deleted TODO on its release ("This TODO is no longer here").

  Driven with real pointer presses, moves and releases; the delete is
  another memex client's, as B-401's.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @parent "Plan the cobalt expedition"
  @gone "Old idea"
  @next "Pay the electricity bill"
  @x 300

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp fresh! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@parent)
    Process.sleep(300)
  end

  # As spex 106: the screen y of the row drawing `title`.
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
    {_x, y} = AppReset.row_point(index)
    y
  end

  defp press!(y) do
    Probes.send_mouse_move(@x, y)
    Process.sleep(80)
    Probes.mouse_down(@x, y)
    Process.sleep(80)
  end

  defp move!(from_y, to_y) do
    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(@x, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(300)
  end

  defp release!(y) do
    Probes.mouse_up(@x, y)
    Process.sleep(400)
  end

  defp delete_elsewhere!(uuid) do
    # Setup, not the gesture under test: another client's delete.
    MemexSeeder.delete_prefixed_as_another_client!(@gone)

    assert AppReset.wait_for_todos(fn todos ->
             not Enum.any?(todos.all, &(&1.uuid == uuid))
           end)
  end

  defp status_text, do: get_in(AppReset.view(), [:status_message, :text])

  defp says_deleted? do
    AppReset.wait_for_view(fn view ->
      match?(%{text: text} when is_binary(text), view.status_message) and
        view.status_message.text =~ ~r/^"#{@gone}" was deleted elsewhere/
    end)
  end

  defp children_of(uuid) do
    Enum.filter(AppReset.todos().all, fn todo ->
      Enum.any?(todo.links || [], fn link ->
        to_string(Map.get(link, :kind)) == "subtask_of" and Map.get(link, :uuid) == uuid
      end)
    end)
  end

  spex "A held list row whose TODO another client deletes",
    description: "ends the drag, says why, and lets the pointer go",
    tags: [:subtasks, :list, :memex, :status] do
    scenario "mid-drag over another row" do
      given_ "#{@gone} held over #{@parent}", context do
        fresh!()
        uuid = AppReset.todo!(@gone).uuid
        from = row_y(@gone)
        to = row_y(@parent)
        press!(from)
        move!(from, to)

        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "no drop-target note while a row is held over another"

        {:ok, Map.merge(context, %{uuid: uuid, parent: AppReset.todo!(@parent).uuid})}
      end

      when_ "another client deletes #{@gone}, the button still down", context do
        delete_elsewhere!(context.uuid)
        {:ok, context}
      end

      then_ "the status line says why the row went, and the drop note goes", context do
        assert says_deleted?(), "status: #{inspect(status_text())}"

        assert AppReset.wait_for_no_text?("drop to make it a subtask"),
               "the drop note is still drawn for a TODO that is gone"

        {:ok, context}
      end

      when_ "the button is released over #{@parent}", context do
        release!(row_y(@parent))
        {:ok, context}
      end

      then_ "nothing moved and nothing opened", context do
        assert children_of(context.parent) == [], "something was moved under #{@parent}"
        assert AppReset.view().selected_uuid == nil, "the release opened a TODO"
        refute (status_text() || "") =~ "Moved", "status line: #{inspect(status_text())}"
        {:ok, context}
      end

      then_ "a press on another row opens it", context do
        Process.sleep(300)
        next = AppReset.todo!(@next).uuid
        AppReset.click_todo!(@next)
        assert AppReset.wait_for_view(&(&1.selected_uuid == next)), "the row press was lost"
        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "a press not yet moved, its release after the delete" do
      given_ "the button down on #{@gone}, not moved", context do
        fresh!()
        uuid = AppReset.todo!(@gone).uuid
        y = row_y(@gone)
        press!(y)
        {:ok, Map.merge(context, %{uuid: uuid, y: y})}
      end

      when_ "another client deletes #{@gone}, then the button is released", context do
        delete_elsewhere!(context.uuid)
        assert says_deleted?(), "status: #{inspect(status_text())}"
        # Where it was pressed: the click it would have been.
        release!(context.y)
        {:ok, context}
      end

      then_ "the release opens nothing", context do
        Process.sleep(300)

        assert AppReset.view().selected_uuid == nil,
               "the release opened the deleted TODO: #{inspect(AppReset.view().selected_uuid)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
