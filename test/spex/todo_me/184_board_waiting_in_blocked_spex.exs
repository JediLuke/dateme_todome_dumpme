defmodule TodoMe.BoardWaitingInBlockedSpex do
  @moduledoc """
  On the board, an open TODO waiting on an open blocker is drawn in the
  Blocked column, whatever its own status, and that status is never changed:
  dropping the card back on Blocked sets nothing, and finishing the blocker
  (here by dragging it to Done) sends the card back to its own column. A
  done TODO with an open blocker stays in Done.

  From QA B-275 piece 4a (INBOX U-011: "they would show up in the blocked
  column aswell"). Before it the board ignored `blocked_by` links.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.AppReset

  @waiting "Water the plants"
  @blocker "Fix the leaking tap"
  @done_waiting "Shipped it"
  @done_blocker "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A waiting TODO is drawn in Blocked",
    description: "the board files a waiting card under Blocked and never changes its status",
    tags: [:links, :kanban] do
    scenario "waiting cards on the board, dropped back, then released by the mouse" do
      given_ "\"#{@waiting}\" waits on \"#{@blocker}\", and the done \"#{@done_waiting}\" on \"#{@done_blocker}\"",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        done_waiting = AppReset.todo!(@done_waiting)
        done_blocker = AppReset.todo!(@done_blocker)

        assert waiting.status == "in_progress" and is_nil(blocker.status) and
                 done_waiting.status == "done" and is_nil(done_blocker.status),
               "the fixture's statuses changed"

        # Setup, not the gesture under test: the picker has its own spex (182).
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)
        TodoStore.add_blocker(done_waiting.uuid, done_blocker.uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 blocked_by(todos, waiting.uuid) == [blocker.uuid] and
                   blocked_by(todos, done_waiting.uuid) == [done_blocker.uuid]
               end),
               "the links were never stored"

        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban)), "the board never opened"

        {:ok,
         Map.merge(context, %{
           waiting: waiting,
           blocker: blocker,
           done_waiting: done_waiting
         })}
      end

      then_ "the waiting card is in Blocked, drawn there, still In progress", context do
        assert AppReset.wait_for_todos(&(column_of(&1, context.waiting.uuid) == :blocked)),
               "\"#{@waiting}\" is in #{inspect(column_of(AppReset.todos(), context.waiting.uuid))}, not :blocked"

        assert column_drawn_in(context.waiting.uuid) == 2,
               "\"#{@waiting}\" is drawn in column #{column_drawn_in(context.waiting.uuid)}, not Blocked (2)"

        assert status_of(context.waiting.uuid) == "in_progress"
        {:ok, context}
      end

      then_ "the done TODO with an open blocker stays in Done", context do
        assert column_of(AppReset.todos(), context.done_waiting.uuid) == :done
        assert column_drawn_in(context.done_waiting.uuid) == 3
        {:ok, context}
      end

      when_ "the waiting card is dragged and let go over the Blocked column", context do
        drag!(card_point!(context.waiting.uuid), column_centre(2))
        {:ok, context}
      end

      then_ "its status is unchanged, and it is still in Blocked", context do
        # A wrong drop is a write; give it time to land before reading.
        TodoStore.sync()

        assert status_of(context.waiting.uuid) == "in_progress",
               "dropping the waiting card on Blocked set its status to " <>
                 inspect(status_of(context.waiting.uuid))

        assert column_of(AppReset.todos(), context.waiting.uuid) == :blocked
        {:ok, context}
      end

      when_ "the blocker's card is dragged to Done", context do
        drag!(card_point!(context.blocker.uuid), column_centre(3))
        {:ok, context}
      end

      then_ "the blocker is done and the waiting card is back in In progress", context do
        assert AppReset.wait_for_todos(fn todos ->
                 status_in(todos, context.blocker.uuid) == "done" and
                   column_of(todos, context.waiting.uuid) == :in_progress
               end),
               "after the drop: blocker #{inspect(status_of(context.blocker.uuid))}, " <>
                 "waiting card in #{inspect(column_of(AppReset.todos(), context.waiting.uuid))}"

        assert poll(fn -> column_drawn_in(context.waiting.uuid) == 1 end),
               "\"#{@waiting}\" is not drawn in In progress (1)"

        assert status_of(context.waiting.uuid) == "in_progress"
        {:ok, context}
      end
    end
  end

  # The board redraws after the store publishes; poll the drawn rect.
  defp poll(fun, tries \\ 30) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && poll(fun, tries - 1)
    end
  end

  # ── store helpers ───────────────────────────────────────────────────────────

  defp blocked_by(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp column_of(todos, uuid) do
    Enum.find_value(todos.board, fn {key, _title, items} ->
      if Enum.any?(items, &(&1.uuid == uuid)), do: key
    end)
  end

  defp status_of(uuid), do: status_in(AppReset.todos(), uuid)

  defp status_in(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> todo.status
    end
  end

  # ── geometry (as spex 22: the board fills the area under the two bars) ─────

  defp board_geometry do
    {:ok, %Scenic.ViewPort{size: {width, height}}} = Scenic.ViewPort.info(:main_viewport)
    top = 56 + 52
    {width, top, height - top - 26}
  end

  defp column_centre(index) do
    {width, top, height} = board_geometry()
    column_width = width / 5
    {index * column_width + column_width / 2, top + height / 2}
  end

  # Which of the five columns the card's rect was actually drawn in.
  defp column_drawn_in(uuid) do
    {width, _top, _height} = board_geometry()
    {left, _top, _w} = card_bounds!(uuid)
    trunc((left + 4) / (width / 5))
  end

  defp card_point!(uuid) do
    {_width, top, _height} = board_geometry()
    {left, card_top, card_width} = card_bounds!(uuid)
    {left + card_width / 2, top + card_top + 32}
  end

  defp card_bounds!(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = Map.get(e, "raw_id") || Map.get(e, :raw_id)
        id == {:todo_card, uuid} or id == inspect({:todo_card, uuid})
      end) || raise "no card with uuid #{uuid} in the semantic table"

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(bounds, key) || Map.get(bounds, String.to_atom(key)) end
    {get.("left"), get.("top"), get.("width")}
  end

  defp drag!({x1, y1}, {x2, y2}) do
    ScenicMcp.Tools.handle_mouse_down(%{"x" => x1, "y" => y1})
    Process.sleep(150)

    for step <- 1..5 do
      t = step / 5
      Probes.send_mouse_move(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
      Process.sleep(60)
    end

    ScenicMcp.Tools.handle_mouse_up(%{"x" => x2, "y" => y2})
    Process.sleep(500)
  end
end
