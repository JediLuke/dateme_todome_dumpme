defmodule TodoMe.GUI.Components.TodoListPane do
  @moduledoc """
  The scrolling list of TODOs.

  Rows are pure primitives drawn by `TodoMe.GUI.Widgets.TodoCard`, so a
  snapshot change rebuilds this component's own graph and nothing else — no
  child processes are created or destroyed. That is what makes a full rebuild
  the cheap option here, and it is why the card stopped being a component
  (`DEEP_DIVE.md` D3/D14).

  Clicks arrive by primitive id: `{:todo_card, uuid}` opens, `{:todo_check,
  uuid}` completes. No rectangle arithmetic, and — importantly — no
  `request_input(:cursor_button)`, because the primitives already carry
  `input:` and asking for it twice delivers every click twice.

  Scrolling is `Widgex.Scrollable` — the shared component merlinex already
  standardised on — rather than an offset and a scrollbar of our own. Two
  things follow that the hand-rolled version got wrong:

  * A wheel tick is a `Graph.modify` of one translate, not a rebuild. The old
    code re-rendered every row and pushed the whole graph per tick, so on a
    long list the events arrived faster than they could be served and the list
    could not be scrolled to its end at all.
  * Clamping is `ScrollState`'s, against content and viewport it owns, so the
    end of the list is exactly reachable and no further.
  """

  use Scenic.Component
  use Widgex.Scrollable, direction: :vertical

  alias Scenic.Graph
  alias TodoMe.Core.Subtasks
  alias TodoMe.GUI.{Commands, LatestSnapshot, Theme}
  alias TodoMe.GUI.Widgets.TodoCard
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @row_gap 4
  @scroll_step 30

  # Matches `Widgex.Scroll.ScrollRenderer`'s own inset, so rows stop where the
  # scrollbar lane begins rather than running underneath it. Defined up here
  # because a module attribute is nil before the line that sets it — a helper
  # above the old definition read `frame.width - nil` and crash-looped the
  # pane on the first mouse move.
  @scrollbar_inset 16
  @turbo_step 100

  # QA B-175 (Q-037): a write took the TODO the details pane has open out of
  # the filtered list.
  @dropped "The TODO you are viewing is no longer visible with the current filters"

  # Pointer travel, in px, before a held row is a drag rather than a click:
  # the board's threshold, so a twitch inside a click is still a click.
  @drag_threshold 8
  # A second press on the same checkbox, or at the same point, within this
  # is the same click.
  @double_click_ms 500

  # A held row near the list's top or bottom edge pulls the list that way, so
  # a drop can reach a row that was off screen (QA Q-025 piece d): the band at
  # each edge, the tick, and the slowest and fastest step a tick scrolls.
  # Deeper into the band, or past the edge, is faster.
  @edge_band 40
  @edge_tick_ms 40
  @edge_step_min 6
  @edge_step_max 30

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "TodoListPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()

    state = %{
      frame: frame,
      todos: todos,
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      turbo?: false,
      hover: nil,
      # nil, or %{start_y:, start_offset:} while the thumb is held. Component
      # local, like every other scroll fact.
      scrollbar_drag: nil,
      # nil, or %{uuid:, from:, at:, dragging?:, target:, pull:, cancelled?:}
      # while a row is held (QA Q-025 piece d); `pull` is the pending edge
      # tick's ref, and `cancelled?` says Esc ended the drag before the
      # release. Component local, like the board's card drag.
      row_drag: nil,
      scroll:
        frame
        |> init_scroll(content_height: length(todos.rows) * row_height())
        |> show_scrollbars()
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    # A cursor kept from the board may be deep in the list (QA B-305), as
    # the board scrolls to one kept from the list (QA B-234).
    scene = ensure_cursor_visible(scene)

    # Only non-positional input is requested here. Rows carry their own.
    # `:key` is only for Shift, which turns the wheel into turbo scroll.
    request_input(scene, [:cursor_scroll, :cursor_pos, :key])

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # ── snapshots ─────────────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    # A burst of writes is drawn once, from its newest snapshot (QA F-005).
    todos = LatestSnapshot.latest(todos)
    old = scene.assigns.state.todos
    state = let_go_of_vanished(scene, old, %{scene.assigns.state | todos: todos})

    # A changed query is a new list, and a new list starts at its top. Without
    # this, sorting a scrolled list left the pane parked at the old offset —
    # a P1-first sort that visibly did not begin with the P1s. Clamping alone
    # cannot express this: the old offset is usually still a *valid* offset,
    # just not the one anybody wants.
    query_changed? =
      old.filter != todos.filter or old.sort != todos.sort or old.search != todos.search

    state =
      if query_changed?,
        do: %{state | scroll: %{resize_content(state) | offset_x: 0.0, offset_y: 0.0}},
        else: %{state | scroll: resize_content(state)}

    # Rows moving under a resting pointer drop the hover, as the wheel's do
    # (QA B-090): a tick that re-sorted the hovered row down the list took
    # its fill along, away from the pointer (QA B-248).
    state =
      if hover_moved?(old, scene.assigns.state.scroll, state),
        do: %{state | hover: nil},
        else: state

    # A write that slides the rows under a held row's still pointer moves the
    # drop target to whichever row is now under it, as the wheel does (QA
    # B-192): the outline rode away with its row, and the release made the
    # held TODO a subtask of the row now drawn below the pointer (QA B-405).
    state =
      if dragging_row?(state),
        do: retarget(state, state.scroll, state.row_drag.at),
        else: state

    # A move of the cursor alone re-fills its two rows: rebuilding every row
    # took 170-230 ms at 1009 TODOs, so ten fast `k`s left the drawn
    # highlight seconds behind the store and the pane (QA B-392).
    scene =
      if cursor_only?(old, todos),
        do: recursor(scene, state, old.cursor),
        else: rerender(scene, state)

    # Chase the cursor only when it moved or the list is a new one. Any other
    # snapshot (a tick, another client's write) leaves the rows where the
    # wheel put them: jumping back to an off-screen cursor slid the ticked row
    # out from under the pointer, so the next click hit another TODO (QA B-164).
    # A write that re-sorts the open TODO is not chased either (T-160, Luke
    # 2026-11-23, replacing Q-037's "keep it in view"): its row moves at
    # once and the list stays where it was, so a triage carries on down the
    # list from the place the TODO left. A write that drops it from the
    # filtered list is said, not scrolled to (QA B-175); so is a re-sort
    # that takes its row out of view (T-161, list spec §4).
    write = if query_changed?, do: nil, else: open_todo_write(old, state)

    case write do
      :dropped -> announce_dropped(state)
      {:moved, way, to} -> announce_moved(state, way, to)
      :in_view -> moved_in_view(state)
      nil -> :ok
    end

    # A held row's pointer is in the list: a chase slid the rows from under
    # it after its drop target was worked out, so the release dropped onto
    # a row the outline never marked (QA B-406). A held scrollbar thumb is
    # the pointer's scroll too: a chase yanked the list and the thumb from
    # under it until the next move (QA B-409).
    chase? = cursor_moved?(old, todos)
    held? = not (is_nil(state.row_drag) and is_nil(state.scrollbar_drag))

    if query_changed? or (chase? and not held?),
      do: {:noreply, ensure_cursor_visible(scene)},
      else: {:noreply, scene}
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state
    state = %{old | view: view}
    # A modal owns the pointer: the row the cursor happened to be over when
    # the dialog opened must not stay lit underneath it.
    state = if modal?(state), do: %{state | hover: nil}, else: state
    {:noreply, review(scene, old, state)}
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # One tick of a held row's pull at an edge. The rows slide under a still
  # pointer, so the drop target is worked out again, as for the wheel (QA
  # B-192); only a new target rebuilds the rows. A tick from an earlier drag,
  # or one the end of the list stopped, does nothing.
  def handle_info(
        {:edge_pull, ref},
        %{assigns: %{state: %{row_drag: %{pull: ref} = drag} = state}} = scene
      ) do
    step = edge_step(state, drag)
    scrolled = %{state.scroll | offset_y: state.scroll.offset_y + step} |> clamp_scroll()

    if scrolled.offset_y == state.scroll.offset_y do
      {:noreply, assign(scene, state: %{state | row_drag: %{drag | pull: nil}})}
    else
      drag = %{drag | pull: next_pull()}
      pulled = retarget(%{state | row_drag: drag}, scrolled, drag.at)

      if pulled.row_drag.target == drag.target,
        do: {:noreply, scroll_to(scene, %{state | row_drag: drag, hover: nil}, scrolled)},
        else: {:noreply, rerender(scene, pulled)}
    end
  end

  def handle_info({:edge_pull, _stale}, scene), do: {:noreply, scene}

  def handle_info(:push_now, scene) do
    scene = assign(scene, push_queued?: false)
    {:noreply, push_graph(scene, scene.assigns.graph)}
  end

  # ── messages ──────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size do
      {:noreply, assign(scene, state: state)}
    else
      # A shorter pane can leave the offset past the new end of the content,
      # which would draw blank space below the last row. It can also leave
      # the cursor's row below the foot, where space completes a TODO nobody
      # can see (QA B-352), as the board's shrink once did (QA B-237). Only
      # a row that was in view is kept there: a press that opens the pane
      # reframes the list before the new cursor arrives, and following the
      # old one would scroll the list away from the row just pressed.
      #
      # A held row or thumb keeps the list where it is, as a write's chase
      # does (QA B-406, B-409): the shrink scrolled the rows from under the
      # pointer, and the release dropped onto a row the outline never marked
      # (QA B-411). A clamped offset still moves them, so the drop target is
      # worked out again from where the pointer now is.
      shown? = cursor_in_view?(scene.assigns.state)
      held? = not (is_nil(state.row_drag) and is_nil(state.scrollbar_drag))
      state = %{state | scroll: ScrollState.update_viewport_size(state.scroll, frame)}
      state = %{state | scroll: resize_content(state)}

      state =
        if dragging_row?(state),
          do: retarget(state, state.scroll, state.row_drag.at),
          else: state

      scene = rerender(scene, state)
      {:noreply, if(shown? and not held?, do: ensure_cursor_visible(scene), else: scene)}
    end
  end

  def handle_put({:set_turbo, turbo?}, scene) do
    {:noreply, assign(scene, state: %{scene.assigns.state | turbo?: turbo?})}
  end

  def handle_put({:ensure_visible, _uuid}, scene), do: {:noreply, ensure_cursor_visible(scene)}

  # A theme switch rebuilds this pane from nothing (T-177 part 3): the
  # scroll goes to the root first and comes back here, so a switch changes
  # colour only (shell spec §4). Clamped, in case the list changed under it.
  def handle_put({:theme_carry, {:list_scroll, offset_y}}, scene) when is_number(offset_y) do
    state = scene.assigns.state
    scrolled = %{state.scroll | offset_y: offset_y} |> clamp_scroll()

    if scrolled.offset_y == state.scroll.offset_y,
      do: {:noreply, scene},
      else: {:noreply, scroll_to(scene, state, scrolled)}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_call(:theme_carry, _from, scene) do
    {:reply, {:list_scroll, scene.assigns.state.scroll.offset_y}, scene}
  end

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── input ─────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # Scenic delivers a positional press to the primitive under the cursor; the
  # release is delivered only to a scene that captured input on the press, so
  # a row that acts on release never hears about the click. `todo_app`'s root
  # scene matches the press for the same reason. Acting on press is also what
  # a list feels like.
  # A checkbox completes its row and, with the pane shut, takes the cursor
  # there too (`Commands.tick/3`, QA F-001); like the caret below, its
  # press blurred the field being typed in (QA B-182). A confirm it opens
  # (open subtasks) keeps the keyboard: `:open_held` skips a dialog.
  # A double-click's second press reopened what its first had completed
  # (QA B-223), so it is let through only after `@double_click_ms`. That
  # holds at the same point too: a row the first press sent out of the list
  # (an `is:open` search) let the next row slide under the pointer, and the
  # second press completed that one as well (QA B-232).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:todo_check, uuid}, scene) do
    now = System.monotonic_time(:millisecond)

    unless second_press?(scene.assigns[:last_check], uuid, coords, now),
      do:
        Commands.run(Commands.tick(scene.assigns.state.todos.all, scene.assigns.state.view, uuid))

    ViewStore.keep_typing()
    {:noreply, assign(scene, last_check: {uuid, coords, now})}
  end

  # A caret opens or shuts its parent and nothing else: no cursor move, no
  # pane. It is drawn over the row, so the row never hears this press. The
  # press blurred the field being typed in, which gets the keyboard back
  # (QA B-181). A double-click's second press shut what its first had opened
  # (QA B-225): held off for `@double_click_ms`, as the checkbox is, and at
  # the same point too: shutting a parent at the scrolled end clamps the
  # list down, and another parent's caret slid under the pointer (QA B-325).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:todo_caret, uuid}, scene) do
    now = System.monotonic_time(:millisecond)

    unless second_press?(scene.assigns[:last_caret], uuid, coords, now),
      do: TodoStore.toggle_expanded(uuid)

    ViewStore.keep_typing()
    {:noreply, assign(scene, last_caret: {uuid, coords, now})}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :list_background, scene) do
    ViewStore.keep_typing()
    {:noreply, scene}
  end

  # A "↻ (loops back)" leaf opens the TODO it repeats, as its own row would
  # on a click. It is not a drag handle: it stands for a row drawn above it.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:todo_loop, uuid}, scene) do
    open_row(uuid)
    {:noreply, scene}
  end

  # A press on a row is a drag *candidate*, as a board card's is (QA Q-025
  # piece d): input is captured so the pointer and the release keep arriving
  # wherever the pointer goes, and the release decides. Back where it was
  # pressed, it is the click it always was; dropped on another row, the held
  # TODO becomes that row's subtask.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:todo_card, uuid}, scene) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button])

    drag = %{
      uuid: uuid,
      from: coords,
      at: coords,
      dragging?: false,
      target: nil,
      pull: nil,
      cancelled?: false
    }

    {:noreply, assign(scene, state: %{scene.assigns.state | row_drag: drag})}
  end

  # A drag Esc cancelled holds the pointer until the release, which then only
  # lets it go; the rows stay as they are under it until then.
  def handle_input(
        {:cursor_pos, _coords},
        _context,
        %{assigns: %{state: %{row_drag: drag}}} = scene
      )
      when is_map(drag) and drag.cancelled? do
    {:noreply, scene}
  end

  def handle_input(
        {:cursor_pos, coords},
        _context,
        %{assigns: %{state: %{row_drag: drag}}} = scene
      )
      when not is_nil(drag) do
    state = scene.assigns.state
    dragging? = drag.dragging? or distance(drag.from, coords) > @drag_threshold
    target = if dragging?, do: drop_row_at(state, coords)
    moved = pull_from_edge(state, %{drag | at: coords, dragging?: dragging?, target: target})

    # A live drag takes the keyboard, so that its Esc cancels the drag and
    # nothing else: the root's Esc would also close the pane or clear the
    # search. Captured, not requested, so the root never hears it.
    if dragging? and not drag.dragging?, do: :ok = capture_input(scene, [:key])

    # Only a new target (or the drag starting) changes what is drawn; every
    # other move inside a row is free.
    if %{moved | at: drag.at, pull: drag.pull} == drag,
      do: {:noreply, assign(scene, state: %{state | row_drag: moved})},
      else: {:noreply, rerender(scene, %{state | row_drag: moved, hover: nil})}
  end

  def handle_input(
        {:cursor_button, {:btn_left, 0, _mods, coords}},
        _context,
        %{assigns: %{state: %{row_drag: drag}}} = scene
      )
      when not is_nil(drag) do
    :ok = release_input(scene)
    state = %{scene.assigns.state | row_drag: nil}

    cond do
      # Esc already ended this drag; the release only lets the pointer go.
      # Like a drop, it opens nothing, so the blurred field gets its
      # keyboard back.
      drag.cancelled? ->
        ViewStore.keep_typing()

      drag.dragging? ->
        drop(drag.uuid, drop_row_at(state, coords), state)
        # The press that began the drag blurred the field being typed in, and
        # a drop opens nothing that would hand the keyboard back: refused for
        # that very draft, it left the field deaf (QA B-193).
        ViewStore.keep_typing()

      true ->
        open_row(drag.uuid)
    end

    {:noreply, rerender(scene, state)}
  end

  # ── the scrollbar, draggable like quillex's ──────────────────────────────
  #
  # The thumb press captures input so the cursor and the release keep arriving
  # once the pointer leaves the 12px lane — nobody drags a scrollbar without
  # overshooting it. Movement maps track pixels to content pixels over the
  # *travel* (track minus thumb), so the thumb tracks the pointer 1:1. Like a
  # caret, a press on the bar opens nothing, so the field it blurred gets the
  # keyboard back (QA B-183).
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, {_x, y}}},
        {:scrollbar_y_thumb, _group},
        scene
      ) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button])
    ViewStore.keep_typing()
    state = scene.assigns.state
    drag = %{start_y: y, start_offset: state.scroll.offset_y}
    {:noreply, assign(scene, state: %{state | scrollbar_drag: drag})}
  end

  # A press on the bare track jumps the view there — the page-to-here everyone
  # expects — and then behaves as a thumb drag without re-pressing.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, {_x, y}}},
        {:scrollbar_y_track, _group},
        scene
      ) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button])
    ViewStore.keep_typing()
    state = scene.assigns.state

    scrolled = %{state.scroll | offset_y: offset_for_track_y(state, y)} |> clamp_scroll()
    scene = scroll_to(scene, state, scrolled)

    state = scene.assigns.state
    drag = %{start_y: y, start_offset: state.scroll.offset_y}
    {:noreply, assign(scene, state: %{state | scrollbar_drag: drag})}
  end

  def handle_input(
        {:cursor_pos, {_x, y}},
        _context,
        %{assigns: %{state: %{scrollbar_drag: drag}}} = scene
      )
      when not is_nil(drag) do
    state = scene.assigns.state
    wanted = drag.start_offset + (y - drag.start_y) * content_per_track_px(state)
    scrolled = %{state.scroll | offset_y: wanted} |> clamp_scroll()

    if scrolled.offset_y == state.scroll.offset_y,
      do: {:noreply, scene},
      else: {:noreply, scroll_to(scene, state, scrolled)}
  end

  def handle_input(
        {:cursor_button, {:btn_left, 0, _mods, _coords}},
        _context,
        %{assigns: %{state: %{scrollbar_drag: drag}}} = scene
      )
      when not is_nil(drag) do
    :ok = release_input(scene)
    {:noreply, assign(scene, state: %{scene.assigns.state | scrollbar_drag: nil})}
  end

  def handle_input({:cursor_scroll, {{_dx, dy}, coords}}, _context, scene) do
    state = scene.assigns.state

    # Scenic's wheel is positive-up; ScrollState's offset is positive-down.
    scrolled =
      %{state.scroll | scroll_speed: if(state.turbo?, do: @turbo_step, else: @scroll_step)}
      |> handle_scroll(-dy)

    # Like `:cursor_pos`, the wheel is requested and keeps arriving under a
    # dialog: turning it over the New TODO dialog scrolled the list behind
    # it, so closing the dialog left you somewhere else (QA B-089).
    cond do
      not within?(state, coords) or modal?(state) -> {:noreply, scene}
      scrolled.offset_y == state.scroll.offset_y -> {:noreply, scene}
      dragging_row?(state) -> {:noreply, rerender(scene, retarget(state, scrolled, coords))}
      true -> {:noreply, scroll_to(scene, state, scrolled)}
    end
  end

  # Esc cancels a live row drag: the outline and the held row's dimming go,
  # any edge pull stops (its next tick is stale), and the keyboard goes back
  # to whoever had it. The pointer stays captured until the release.
  def handle_input(
        {:key, {:key_esc, 1, _mods}},
        _context,
        %{assigns: %{state: %{row_drag: %{dragging?: true} = drag}}} = scene
      ) do
    :ok = release_input(scene, [:key])
    cancelled = %{drag | dragging?: false, target: nil, pull: nil, cancelled?: true}
    {:noreply, rerender(scene, %{scene.assigns.state | row_drag: cancelled, hover: nil})}
  end

  # PR-VIEW-11's turbo scroll: the wheel goes faster while Shift is held. A
  # wheel event carries no modifiers, so the pane watches Shift itself; the
  # turbo flag was only ever set by a `put` nobody made (QA B-109). A release
  # that a capturing widget swallowed is corrected by the next key's mods.
  def handle_input({:key, {key, value, _mods}}, _context, scene)
      when key in [:key_leftshift, :key_rightshift] do
    {:noreply, assign(scene, state: %{scene.assigns.state | turbo?: value != 0})}
  end

  def handle_input({:key, {_key, _value, mods}}, _context, scene) do
    turbo? = :shift in List.wrap(mods)
    {:noreply, assign(scene, state: %{scene.assigns.state | turbo?: turbo?})}
  end

  def handle_input({:cursor_pos, coords}, _context, scene) do
    state = scene.assigns.state

    # The scrollbar lane is not a row: hovering the bar used to highlight
    # whatever row happened to share its y.
    # `:cursor_pos` is requested, not positional, so it keeps arriving while
    # a dialog covers the list. Hovering rows through a modal was the first
    # thing hand-QA noticed on the New TODO screen.
    hover =
      if within?(state, coords) and not in_scrollbar_lane?(state, coords) and
           not modal?(state),
         do: row_at(state, coords),
         else: nil

    if hover == state.hover do
      {:noreply, scene}
    else
      {:noreply, rehover(scene, state, hover)}
    end
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # A click both moves the cursor and opens the TODO, so the keyboard picks
  # up where the mouse left off rather than from wherever it last was.
  defp open_row(uuid) do
    unless ViewStore.switch_refused?(uuid), do: TodoStore.set_cursor(uuid)
    ViewStore.open_details(uuid)
  end

  # ── dragging a row onto another (QA Q-025 piece d) ───────────────────────

  defp distance({x1, y1}, {x2, y2}), do: :math.sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2)

  # The row a drop would land on: one under the pointer, inside the pane and
  # clear of the scrollbar lane; nil anywhere else (a drop there does nothing).
  defp drop_row_at(state, coords) do
    if within?(state, coords) and not in_scrollbar_lane?(state, coords),
      do: row_at(state, coords)
  end

  # What a drop of `uuid` onto `target` would do: `{:ok, parent}`, or a
  # refusal the status line explains. The same rules as "make subtask of…":
  # never itself, never anything below it, and its parent already is one.
  defp drop_verdict(%{todos: todos, view: view}, uuid, target) do
    by_uuid = Map.new(todos.all, &{&1.uuid, &1})

    with %Memelex.TidBit{} = todo <- Map.get(by_uuid, uuid),
         %Memelex.TidBit{} = parent <- Map.get(by_uuid, target) do
      cond do
        uuid == target -> {:refused, :itself, todo, parent}
        Subtasks.would_cycle?(todos.all, uuid, target) -> {:refused, :subtree, todo, parent}
        Subtasks.parent_uuid(todo) == target -> {:refused, :already, todo, parent}
        Map.get(view, :pane_unsaved?, false) -> {:refused, :editing, todo, parent}
        true -> {:ok, todo, parent}
      end
    else
      _gone -> nil
    end
  end

  # Another client deleted the held row's TODO (QA B-403): the drag ends as
  # Esc ends it, and the status line says why the row went from under the
  # pointer. A press not yet a drag ends too, or its release would open the
  # deleted TODO. The pointer stays captured until the release.
  defp let_go_of_vanished(scene, old, %{row_drag: %{cancelled?: false} = drag} = state) do
    held = Enum.find(old.all, &(&1.uuid == drag.uuid))

    if held && not Enum.any?(state.todos.all, &(&1.uuid == drag.uuid)) do
      if drag.dragging?, do: :ok = release_input(scene, [:key])
      ViewStore.show_status(~s("#{title(held)}" was deleted elsewhere), :warning)
      cancelled = %{drag | dragging?: false, target: nil, pull: nil, cancelled?: true}
      %{state | row_drag: cancelled, hover: nil}
    else
      state
    end
  end

  defp let_go_of_vanished(_scene, _old, state), do: state

  defp drop(_uuid, nil, _state), do: :ok

  defp drop(uuid, target, state) do
    case drop_verdict(state, uuid, target) do
      {:ok, todo, parent} ->
        # `set_parent/2` records the old parent in the TODO's history and
        # opens the new parent's row, so the moved TODO stays in view.
        TodoStore.set_parent(uuid, target)
        ViewStore.show_status(~s(Moved "#{title(todo)}" under "#{title(parent)}"))

      {:refused, :itself, _todo, _parent} ->
        :ok

      {:refused, why, todo, parent} ->
        ViewStore.show_status(refusal(why, todo, parent), :warning)

      nil ->
        :ok
    end
  end

  defp refusal(:subtree, todo, parent),
    do: ~s(Can't move "#{title(todo)}" under its own subtask "#{title(parent)}")

  defp refusal(:already, todo, parent),
    do: ~s("#{title(todo)}" is already a subtask of "#{title(parent)}")

  defp refusal(:editing, todo, _parent),
    do: ~s(Unable to move "#{title(todo)}": editing in progress)

  defp title(%Memelex.TidBit{title: title}), do: title || "Untitled"

  # The row under a live drag says what a drop there would do: an accent
  # outline and "drop to make it a subtask", or a warning outline and why
  # not. The held row itself is drawn muted.
  defp drop_mark(%{row_drag: %{dragging?: true, uuid: uuid, target: target}} = state, row_uuid)
       when target == row_uuid do
    case drop_verdict(state, uuid, target) do
      # Allowed, but said before the release (QA Q-040); the outline keeps
      # its colour, since amber is a refusal.
      {:ok, _todo, %Memelex.TidBit{status: status}} when status in ["done", "cancelled"] ->
        {:accent, "drop: its parent is #{status}"}

      {:ok, _todo, _parent} ->
        {:accent, "drop to make it a subtask"}

      {:refused, :itself, _todo, _parent} ->
        nil

      {:refused, :subtree, _todo, _parent} ->
        {:warning, "can't: it is below the held TODO"}

      {:refused, :already, _todo, _parent} ->
        {:warning, "already its parent"}

      {:refused, :editing, _todo, _parent} ->
        {:warning, "editing in progress"}

      nil ->
        nil
    end
  end

  defp drop_mark(_state, _row_uuid), do: nil

  defp held?(%{row_drag: %{dragging?: true, uuid: uuid}}, row_uuid), do: uuid == row_uuid
  defp held?(_state, _row_uuid), do: false

  defp dragging_row?(%{row_drag: %{dragging?: true}}), do: true
  defp dragging_row?(_state), do: false

  # Starts the edge ticks when a held row reaches a band and none is pending;
  # each tick schedules the next until the pointer leaves the band, the list
  # reaches its end, or the drag ends.
  defp pull_from_edge(state, %{pull: nil} = drag) do
    if edge_step(state, drag) == 0, do: drag, else: %{drag | pull: next_pull()}
  end

  defp pull_from_edge(_state, drag), do: drag

  defp next_pull do
    ref = make_ref()
    Process.send_after(self(), {:edge_pull, ref}, @edge_tick_ms)
    ref
  end

  # How far a held row pulls the list per tick: negative up, positive down,
  # 0 not at all. Only toward the edge the pointer moved to, past where the
  # press began: a row grabbed inside a band, or nudged away from its edge,
  # doesn't run off with the list. Off the pane's sides nothing pulls.
  defp edge_step(%{frame: frame}, %{dragging?: true, from: {_fx, from_y}, at: {x, y}}) do
    height = frame.size.height

    cond do
      x < 0 or x > frame.size.width -> 0
      y < @edge_band and y < from_y -> -edge_pull_step(@edge_band - y)
      y > height - @edge_band and y > from_y -> edge_pull_step(y - (height - @edge_band))
      true -> 0
    end
  end

  defp edge_step(_state, _drag), do: 0

  defp edge_pull_step(depth) do
    share = min(depth / @edge_band, 1.0)
    round(@edge_step_min + (@edge_step_max - @edge_step_min) * share)
  end

  # The wheel slides the rows under a pointer that has not moved, so the
  # drop target is whichever row is now under it. Only a move used to work it
  # out again, and the outline stayed on a row the release would not drop
  # onto (QA B-192).
  defp retarget(%{row_drag: drag} = state, scrolled, coords) do
    state = %{state | scroll: scrolled, hover: nil}
    %{state | row_drag: %{drag | target: drop_row_at(state, coords)}}
  end

  # ── scrolling ─────────────────────────────────────────────────────────────

  @doc """
  How many rows a pane in `frame` draws whole: Page Up/Down's step, so one
  press moves one screenful and no row goes by undrawn (QA B-395).
  """
  def page_rows(%Widgex.Frame{size: %{height: height}}),
    do: max(floor((height + @row_gap) / row_height()), 1)

  defp row_height, do: Theme.height(:row) + @row_gap

  # The tree's rows, "↻" leaves included, are what is drawn (QA B-165): every
  # index below a loop would be one slot off if this counted `visible`.
  defp content_height(state), do: length(state.todos.rows) * row_height()

  defp resize_content(state) do
    state.scroll
    |> ScrollState.update_content_size(state.frame.size.width, content_height(state))
    |> show_scrollbars()
  end

  @doc false
  # Requested input is broadcast to every requesting scene on every pointer
  # move, converted into that scene's local coordinates but *never hit-tested*
  # (`Scenic.ViewPort.do_requested_input/3` only drops a miss for
  # `:cursor_button`). Without this check the pane highlighted a row whenever
  # the pointer moved anywhere in the window — over the details pane, over the
  # tools bar — and scrolled while the pointer was somewhere else entirely.
  defp modal?(%{view: view}), do: Map.get(view, :dialog) != nil

  defp within?(%{frame: frame}, {x, y}) do
    x >= 0 and x <= frame.size.width and y >= 0 and y <= frame.size.height
  end

  # A wheel tick moves one translate and the scrollbar thumb. Re-rendering
  # instead — which is what this component used to do — rebuilds every row in
  # the list on every tick.
  # Content pixels per track pixel, over the travel the thumb actually has.
  defp content_per_track_px(%{scroll: scroll, frame: frame}) do
    track = frame.size.height - 4
    {_pos, thumb_height} = ScrollState.scrollbar_thumb(scroll, :y)
    travel = max(track - thumb_height * (track / scroll.viewport_height), 1)
    max_offset = max(scroll.content_height - scroll.viewport_height, 0)
    max_offset / travel
  end

  # The offset that centres the thumb on a track press.
  defp offset_for_track_y(%{scroll: scroll, frame: frame} = state, y) do
    {_pos, thumb_height} = ScrollState.scrollbar_thumb(scroll, :y)
    scale = (frame.size.height - 4) / scroll.viewport_height
    (y - 2 - thumb_height * scale / 2) * content_per_track_px(state)
  end

  defp clamp_scroll(%ScrollState{} = scroll) do
    max_offset = max(scroll.content_height - scroll.viewport_height, 0)
    %{scroll | offset_y: scroll.offset_y |> max(0) |> min(max_offset)}
  end

  defp in_scrollbar_lane?(%{scroll: scroll, frame: frame}, {x, _y}) do
    ScrollState.scrollable_y?(scroll) and x >= frame.size.width - @scrollbar_inset
  end

  # The hover fill is drawn into its row, so it rode away with the row while
  # the pointer stayed put, lighting a row a click wouldn't hit (QA B-090).
  # Content moving under a resting pointer drops the hover instead: one
  # rebuild, then the cheap path below; the next `:cursor_pos` restores it.
  defp scroll_to(scene, %{hover: hover} = state, scrolled) when hover != nil do
    state = %{state | hover: nil}
    scroll_to(assign(scene, graph: refill(scene.assigns.graph, hover, state)), state, scrolled)
  end

  defp scroll_to(scene, state, scrolled) do
    graph =
      scene.assigns.graph
      |> update_scroll_transform(:rows, state.scroll, scrolled)
      |> update_scrollbars(state.scroll, scrolled, state.frame)

    scene
    |> assign(state: %{state | scroll: scrolled})
    |> push(graph)
  end

  # Keeps the keyboard cursor on screen. Without this, holding `j` walks the
  # highlight off the bottom and the list looks frozen.
  defp ensure_cursor_visible(scene) do
    state = scene.assigns.state

    case cursor_rect(state) do
      nil ->
        scene

      row ->
        scrolled = scroll_to_show(state.scroll, row)

        if scrolled.offset_y == state.scroll.offset_y,
          do: scene,
          else: scroll_to(scene, state, scrolled)
    end
  end

  # A cursor that had no row (a search hid the open TODO, Q-027) and that a
  # write lands on row 1, after the pane's × or a delete of that TODO, is
  # no move anyone made: chasing it took the list to its top from under the
  # pointer (QA B-356). `j` from there changes no TODO, so it is followed.
  defp cursor_moved?(old, todos) do
    old.cursor != todos.cursor and
      (Enum.any?(old.rows, &(&1.uuid == old.cursor and not &1.loop?)) or old.all == todos.all)
  end

  defp cursor_in_view?(state) do
    case cursor_rect(state) do
      nil -> false
      row -> scroll_to_show(state.scroll, row).offset_y == state.scroll.offset_y
    end
  end

  defp cursor_rect(state) do
    cursor = state.todos.cursor

    case Enum.find_index(state.todos.rows, &(&1.uuid == cursor and not &1.loop?)) do
      nil -> nil
      index -> {0, index * row_height(), state.frame.size.width, row_height()}
    end
  end

  # What a snapshot's write did to the TODO the details pane has open:
  # `:dropped` when it was a row and no longer is (the filter or search now
  # hides it; a subtask still drawn under a dimmed parent is still a row),
  # `{:moved, :down | :up, index}` when a re-sort put its row somewhere not
  # wholly in view (the list does not follow it, T-160; a 4-px sliver at the
  # foot is not in view, QA B-345), `:in_view` for a re-sort that keeps it
  # in view, nil for anything else, including snapshots that didn't change it.
  # `state` carries the new rows' scroll, which T-160 leaves where it was.
  defp open_todo_write(old, %{todos: todos, view: view} = state) do
    uuid = view.selected_uuid

    with true <- is_binary(uuid) and todos.cursor == uuid,
         %{} = before <- Enum.find(old.all, &(&1.uuid == uuid)),
         %{} = now <- Enum.find(todos.all, &(&1.uuid == uuid)),
         true <- before != now,
         from when is_integer(from) <- row_index(old.rows, uuid) do
      case row_index(todos.rows, uuid) do
        nil -> :dropped
        ^from -> nil
        to -> if wholly_on_screen?(state, to), do: :in_view, else: {:moved, way(from, to), to}
      end
    else
      _unchanged -> nil
    end
  end

  defp way(from, to) when to > from, do: :down
  defp way(_from, _to), do: :up

  defp wholly_on_screen?(state, index) do
    top = index * row_height()

    top >= state.scroll.offset_y and
      top + Theme.height(:row) <= state.scroll.offset_y + state.frame.size.height
  end

  # Where a re-sort took the open TODO's row, when the list did not follow
  # it there (T-161, list spec §4): `Moved "X" down to row 12`, counting the
  # rows as drawn from 1. A line the gesture itself left that already names
  # this TODO (`Moved "X" under "Y"` from a drop) says more, and stays; this
  # function's own earlier line does not, or a second re-sort within the
  # line's few seconds would leave it naming the row the TODO has just left.
  defp announce_moved(state, way, index) do
    quoted = quoted_open_title(state)

    unless names_open_todo?(state.view, quoted),
      do: ViewStore.show_status("Moved #{quoted} #{way} to row #{index + 1}")
  end

  # A re-sort that leaves the open TODO's row wholly in view is no move for
  # `j`/`k` either: they step from where it is drawn, as from any row, and
  # the old place the store keeps for them (`moved_from`, T-161) is only for
  # a row that left view (list spec §4, T-168). Before, a one-place move down
  # made `j` light the row now drawn above it.
  defp moved_in_view(state) do
    TodoStore.moved_in_view(state.view.selected_uuid)
    withdraw_moved(state)
  end

  # A re-sort that brings the open TODO's row back into view says nothing
  # (T-161), but a `Moved "X" … to row N` line still showing from an earlier
  # one now names a row it has left: it goes. Only while it still reads that
  # line, so a newer message is never cleared.
  defp withdraw_moved(state) do
    case Map.get(state.view, :status_message) do
      %{text: text} when is_binary(text) ->
        if row_moved_line?(text, quoted_open_title(state)), do: ViewStore.clear_status(text)

      _none ->
        :ok
    end
  end

  # The gesture that dropped the open TODO may already have said what it did
  # ("Completed "X" and 2 subtasks", from the complete confirm), and the
  # store's publish comes after that line: replacing it lost the half that
  # says what happened (QA B-179). The status line clears itself within
  # seconds, so a line still showing that names this TODO is this gesture's;
  # the note is joined to it. Otherwise the note stands alone. An earlier
  # re-sort's `Moved "X" … to row N` is not this gesture's, and is replaced.
  defp announce_dropped(%{view: view} = state) do
    quoted = quoted_open_title(state)

    if names_open_todo?(view, quoted) do
      text = view.status_message.text

      ViewStore.amend_status(
        text,
        text <> "; it is no longer visible with the current filters"
      )
    else
      ViewStore.show_status(@dropped)
    end
  end

  defp quoted_open_title(%{todos: todos, view: view}) do
    todo = Enum.find(todos.all, &(&1.uuid == view.selected_uuid))
    ~s("#{title(todo)}")
  end

  # Whether the status line is one the current gesture left about the open
  # TODO: it quotes its title, and is not a row-move line from an earlier
  # re-sort (which says where the row was, not what the gesture did).
  defp names_open_todo?(view, quoted) do
    case Map.get(view, :status_message) do
      %{text: text} when is_binary(text) ->
        String.contains?(text, quoted) and not row_moved_line?(text, quoted)

      _none ->
        false
    end
  end

  defp row_moved_line?(text, quoted),
    do: text =~ ~r/\AMoved #{Regex.escape(quoted)} (down|up) to row \d+\z/u

  defp row_index(rows, uuid), do: Enum.find_index(rows, &(&1.uuid == uuid and not &1.loop?))

  defp hover_moved?(_old, _old_scroll, %{hover: nil}), do: false

  defp hover_moved?(old, old_scroll, %{hover: uuid} = state) do
    row_index(old.rows, uuid) != row_index(state.todos.rows, uuid) or
      old_scroll.offset_y != state.scroll.offset_y
  end

  # `y` is already local to this component — the parent places it with a
  # `translate` of the same pin the frame carries — so subtracting the pin
  # again, as this used to, shifted every hover by the height of the title and
  # tools bars (108px, most of two rows).
  defp row_at(state, {_x, y}) do
    index = floor((y + state.scroll.offset_y) / row_height())

    with true <- index >= 0,
         %{uuid: uuid} <- Enum.at(state.todos.rows, index),
         # Rows are `Theme.height(:row)` tall with `@row_gap` between them; a
         # point in the gap belongs to no row rather than to the one above.
         true <- rem_within_row?(y + state.scroll.offset_y) do
      uuid
    else
      _miss -> nil
    end
  end

  defp rem_within_row?(content_y) do
    content_y - floor(content_y / row_height()) * row_height() <= Theme.height(:row)
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  # A hover change re-fills the two rows it leaves and enters. Rebuilding
  # every row instead took 175-450 ms at 1009 TODOs, so a pointer swept over
  # ten rows left the list 1.5 s behind it, and a press waited that long to
  # open its row (QA B-368).
  defp rehover(scene, state, hover) do
    state = %{state | hover: hover}

    graph =
      [scene.assigns.state.hover, hover]
      |> Enum.reject(&is_nil/1)
      |> Enum.reduce(scene.assigns.graph, &refill(&2, &1, state))

    scene |> assign(state: state) |> push(graph)
  end

  defp refill(graph, uuid, state) do
    hover? = uuid == state.hover
    cursor? = uuid == state.todos.cursor
    card = TodoCard.surface_fill(uuid == state.view.selected_uuid, cursor?, hover?)
    loop = if hover?, do: Theme.color(:card_hover), else: Theme.color(:surface)

    graph =
      graph
      |> Graph.modify({:todo_card, uuid}, &Scenic.Primitive.put_style(&1, :fill, card))
      |> Graph.modify({:todo_loop, uuid}, &Scenic.Primitive.put_style(&1, :fill, loop))

    case Enum.find(state.todos.all, &(&1.uuid == uuid)) do
      nil ->
        graph

      todo ->
        accent = TodoCard.accent_color(todo, cursor?)
        Graph.modify(graph, {:todo_accent, uuid}, &Scenic.Primitive.put_style(&1, :fill, accent))
    end
  end

  # A snapshot that differs only in its cursor (a `j`, a click's cursor):
  # every row but the two the cursor leaves and enters is drawn as it was.
  defp cursor_only?(old, todos) do
    old.cursor != todos.cursor and
      Map.drop(old, [:cursor, :revision]) == Map.drop(todos, [:cursor, :revision])
  end

  defp recursor(scene, state, old_cursor) do
    graph =
      [old_cursor, state.todos.cursor]
      |> Enum.reject(&is_nil/1)
      |> Enum.reduce(scene.assigns.graph, &refill(&2, &1, state))

    scene |> assign(state: state) |> push(graph)
  end

  # Rows draw two things from the view: the open TODO's fill, and (via
  # a modal dropping it) the hover. Any other view snapshot, a status line or
  # a menu, changes no row, and rebuilding all 1009 for each, and twice for
  # each `j` with the pane open, kept the list seconds behind (QA B-392).
  defp review(scene, old, state) do
    open = Enum.uniq([old.view.selected_uuid, state.view.selected_uuid])
    unhover = if old.hover != state.hover, do: [old.hover], else: []

    if length(open) == 1 and unhover == [] do
      assign(scene, state: state)
    else
      graph =
        open
        |> Enum.reject(&is_nil/1)
        |> Enum.reduce(scene.assigns.graph, &refill(&2, &1, state))

      graph = Enum.reduce(unhover, graph, &refill(&2, &1, state))
      scene |> assign(state: state) |> push(graph)
    end
  end

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state) |> push(graph)
  end

  # One push per pass through the mailbox. `push_graph/2` compiles the whole
  # graph, every row, so at 1009 TODOs each push costs tens of ms, and a
  # held `j` (a repeat every 35 ms, two snapshots each with the pane open)
  # queued pushes faster than they were served: the drawn highlight, and the
  # rows a press was hit-tested against, fell behind the store (QA B-394).
  # A change still lands in the graph at once; only the push waits behind
  # the messages already queued, so a burst is drawn once, as it ended.
  defp push(scene, graph) do
    scene = assign(scene, graph: graph)

    if scene.assigns[:push_queued?] do
      scene
    else
      send(self(), :push_now)
      assign(scene, push_queued?: true)
    end
  end

  defp render(%{todos: %{visible: []}} = state), do: empty_state(state)

  # The background hears a press too: one below the last row (or in a gap
  # between rows) opens nothing, but blurred the field being typed in, and
  # nothing else heard it to give the keyboard back (QA B-184).
  defp render(state) do
    Graph.build()
    |> Scenic.Primitives.rect(state.frame.size.box,
      id: :list_background,
      fill: Theme.color(:surface),
      input: [:cursor_button]
    )
    |> scrollable_group(state.scroll, state.frame, fn g -> rows(g, state) end, id: :rows)
    # scenic_driver_local leaks the rows' scissor (the pane minus the lane)
    # onto later siblings, so bars drawn bare after it are clipped to
    # nothing: hit-testable, never painted (QA B-088). A scissor of their own
    # replaces the leaked one. `update_scrollbars/4` finds them by id inside.
    |> Scenic.Primitives.group(&render_scrollbars(&1, state.scroll, state.frame),
      id: :scrollbar_clip,
      scissor: state.frame.size.box
    )
  end

  defp rows(graph, state) do
    width =
      if ScrollState.scrollable_y?(state.scroll),
        do: state.frame.size.width - @scrollbar_inset,
        else: state.frame.size.width

    all = state.todos.all
    by_uuid = Map.new(all, &{&1.uuid, &1})

    state.todos.rows
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {row, index}, acc ->
      todo = Map.fetch!(by_uuid, row.uuid)

      frame =
        Widgex.Frame.new(%{pin: {0, index * row_height()}, size: {width, Theme.height(:row)}})

      if row.loop?,
        do: loop_leaf(acc, todo, row, frame, state),
        else: draw_row(acc, todo, row, frame, state, by_uuid)
    end)
  end

  # A nested row is under its parent already, so only a top-level one (a
  # loop's oldest member) keeps the "↳ parent" badge.
  defp draw_row(graph, todo, row, frame, state, by_uuid) do
    parent = if row.depth == 0, do: Map.get(by_uuid, Subtasks.parent_uuid(todo))
    mark = drop_mark(state, todo.uuid)

    graph
    |> TodoCard.draw(%{
      tidbit: todo,
      variant: :row,
      selected?: todo.uuid == state.view.selected_uuid,
      cursor?: todo.uuid == state.todos.cursor,
      hover?: todo.uuid == state.hover,
      subtask_progress: Subtasks.progress(state.todos.all, todo.uuid),
      waiting: Map.get(state.todos.waiting, todo.uuid),
      wait_loop?: Map.get(row, :wait_loop?, false),
      parent_title: parent && (parent.title || "Untitled"),
      depth: row.depth,
      caret: row.caret,
      muted?: row.context? or held?(state, todo.uuid),
      note: if(mark, do: elem(mark, 1), else: row_note(row)),
      frame: frame
    })
    |> drop_outline(mark, frame)
  end

  # Drawn after the row, so it sits on the row's own border.
  defp drop_outline(graph, nil, _frame), do: graph

  defp drop_outline(graph, {color, _note}, frame) do
    Scenic.Primitives.rrect(graph, {frame.size.width, frame.size.height, Theme.radius()},
      stroke: {2, Theme.color(color)},
      translate: frame.pin.point
    )
  end

  # Children the query left out are counted on an open parent; behind a shut
  # caret the "n/m" pill already says how many there are.
  defp row_note(%{more_levels: n}) when n > 0, do: "#{n} more #{plural(n, "level")}"

  defp row_note(%{hidden: n, caret: :expanded}) when n > 0,
    do: "#{n} #{plural(n, "subtask")} hidden"

  defp row_note(_row), do: nil

  defp plural(1, word), do: word
  defp plural(_n, word), do: word <> "s"

  # The TODO a loop comes back to, once more, muted: a press opens it.
  defp loop_leaf(graph, todo, row, frame, state) do
    x = TodoCard.row_left(row.depth)
    hover? = todo.uuid == state.hover

    Scenic.Primitives.group(
      graph,
      fn g ->
        g
        |> Scenic.Primitives.rrect({frame.size.width, frame.size.height, Theme.radius()},
          id: {:todo_loop, todo.uuid},
          fill: if(hover?, do: Theme.color(:card_hover), else: Theme.color(:surface)),
          stroke: {1, Theme.color(:border)},
          input: [:cursor_button]
        )
        |> Scenic.Primitives.text("\u21bb #{todo.title || "Untitled"} (loops back)",
          font: Theme.font_name(),
          font_size: Theme.font_size(:body),
          fill: Theme.color(:text_muted),
          translate: {x, frame.size.height / 2 + 2}
        )
      end,
      translate: frame.pin.point
    )
  end

  # The empty state says which of the two empties this is, because "no TODOs"
  # when a search is running is a different message from "no TODOs at all".
  defp empty_state(%{frame: frame, todos: todos}) do
    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :list_background,
      fill: Theme.color(:surface),
      input: [:cursor_button]
    )
    |> draw_empty_text(frame, todos)
  end

  # The headline and hint, centred a third of the way down the frame. The
  # Board draws the same lines with no memex open (Merlinex M-399 F-315).
  @doc false
  def draw_empty_text(graph, frame, todos) do
    {headline, hint} = empty_text(todos, frame.size.width - Theme.space(:md) * 2)

    graph
    |> Scenic.Primitives.text(headline,
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3}
    )
    |> Scenic.Primitives.text(hint,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3 + 28}
    )
  end

  # With no memex open (a hosted TodoMe after Close Memex) there is nothing
  # to press n for: New TODO says "No memex is open" (Merlinex M-398 F-314).
  @doc false
  def empty_text(%{memex?: false}, _width),
    do: {"No memex is open", "File \u2192 Open Memex or New Memex"}

  # With no TODOs at all no query is at fault, so a search or preset doesn't
  # change the message (QA B-440).
  def empty_text(%{all: []}, _width), do: {"No TODOs yet", "press n to make the first one"}

  # A long query is cut with "…" inside its quotes, so the centred headline
  # stays inside the list however much was typed (QA B-222).
  def empty_text(%{search: search}, width) when search != "" do
    {quoted("No TODOs match ", search, width, Theme.font_size(:heading)),
     "esc or the x button clears the search"}
  end

  def empty_text(_todos, _width),
    do: {"Nothing in this filter", "pick another filter, or press n"}

  defp quoted(prefix, text, width, size) do
    %{metrics: metrics} = Theme.font(size)
    room = width - FontMetrics.width(prefix <> "\"\"", size, metrics)

    # Whole when it fits: the cut keeps room for its "…" (QA B-384).
    shortened =
      cond do
        room <= 0 -> nil
        FontMetrics.width(text, size, metrics) <= room -> text
        true -> FontMetrics.shorten(text, room, size, metrics, terminator: "…")
      end

    case shortened do
      ^text ->
        prefix <> "\"" <> text <> "\""

      # No gap before a cut's "…" (QA B-255, as B-241).
      shortened when is_binary(shortened) ->
        prefix <> "\"" <> String.replace(shortened, ~r/\s+…$/u, "…") <> "\""

      _no_room ->
        prefix <> "\"…\""
    end
  end

  # The second press of a double-click: within `@double_click_ms` of the last,
  # on the same TODO or at the same point, whatever is under it now.
  defp second_press?({last_uuid, {lx, ly}, at}, uuid, {x, y}, now),
    do:
      now - at < @double_click_ms and
        (last_uuid == uuid or (abs(x - lx) <= 4 and abs(y - ly) <= 4))

  defp second_press?(_no_recent_press, _uuid, _coords, _now), do: false
end
