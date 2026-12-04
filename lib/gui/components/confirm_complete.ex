defmodule TodoMe.GUI.Components.ConfirmComplete do
  @moduledoc """
  Confirmation before completing a TODO that still has open subtasks, or
  still waits on open blockers.

  INBOX U-008 item 6 (Q-014, the user's "ask each time"; QA B-076 piece 3b):
  **Complete all** finishes the TODO and every open TODO below it, **Just
  this one** finishes only the TODO, and Cancel (or Esc, the root's) changes
  nothing. `TodoMe.GUI.Commands.complete/2` decides whether to ask, so every
  complete route reaches this one question; with no open subtasks nothing
  asks, and reopening never does.

  A TODO waiting on open blockers asks too (INBOX U-011's "Ask first", QA
  B-275 piece 6): "It's blocked by N open TODOs." With no open subtasks
  there is nothing for Complete all to finish, so it is parked and the
  middle answer reads **Complete anyway**; the blockers are never touched.
  Complete all finishes open subtasks that wait too, so it says when they
  do: "Its subtasks are blocked by N open TODOs." (QA B-369), counting only
  blockers outside what Complete all finishes, as ConfirmDelete counts what
  its subtasks block (B-303).

  The TODO comes from the view's `dialog_target`, not the selection: the
  list's space completes the cursor's TODO without opening it. Enter is Just
  this one, the narrow answer, as in `ConfirmDelete`.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.Core.{Blockers, Subtasks}
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.{Button, Dropdown}
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @panel {480, 180}

  # Taller by this for each line past the first, as in ConfirmDelete.
  @line_step 28

  # A press on the scrim this soon after opening is a double-click's second.
  @double_click_ms 500

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000

  # Left to right, as drawn. The ring starts on the answer Enter always gave.
  @button_ids [:confirm_complete_no, :confirm_complete_one, :confirm_complete_all]
  @first_focus :confirm_complete_one

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ConfirmComplete needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    open? = view.dialog == :confirm_complete
    {todo, open, blocked, below_blocked} = if open?, do: target(view), else: {nil, 0, 0, 0}

    state = %{
      frame: frame,
      todo: todo,
      open: open,
      blocked: blocked,
      below_blocked: below_blocked,
      open?: open?,
      focused: @first_focus
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # Permanent layer; see the note in NewTodoDialog. The target is read once,
  # when the dialog opens, as ConfirmDelete does.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    open? = view.dialog == :confirm_complete
    state = scene.assigns.state

    cond do
      open? and not state.open? ->
        request_input(scene, [:key])
        {todo, open, blocked, below_blocked} = target(view)
        scene = assign(scene, opened_at: System.monotonic_time(:millisecond))

        rerender(scene, %{
          state
          | open?: true,
            todo: todo,
            open: open,
            blocked: blocked,
            below_blocked: below_blocked,
            focused: @first_focus
        })

      state.open? and not open? ->
        unrequest_input(scene, [:key])
        rerender(scene, %{state | open?: false, todo: nil, open: 0, blocked: 0, below_blocked: 0})

      true ->
        {:noreply, scene}
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  def handle_info({:end_pick_hold, ref}, scene),
    do: {:noreply, Dropdown.end_pick_hold(scene, ref)}

  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    rerender(scene, %{scene.assigns.state | frame: frame})
  end

  # While the host (Merlinex) holds the keys, for a menu it opened by F10,
  # this prompt, which asks for keys itself, would still hear them: Enter
  # under the open menu answered it (Merlinex M-551, F-454). The root says
  # who has the keys, as it tells NewTodoDialog.
  def handle_put({:host_keys, host_keys?}, scene),
    do: {:noreply, assign(scene, host_keys?: host_keys?)}

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast(_message, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_event(_event, _from, scene), do: {:halt, scene}

  @impl Scenic.Scene
  def handle_input({:key, _key}, _context, %{assigns: %{host_keys?: false}} = scene),
    do: {:noreply, scene}

  # Just after a mouse answer every press arrives captured: see `held/2`.
  def handle_input({:cursor_button, press}, _context, %{assigns: %{pick_hold: {_, _}}} = scene),
    do: {:noreply, Dropdown.held_press(scene, press)}

  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        :confirm_complete_one,
        scene
      ),
      do: scene |> confirm(:one) |> held(coords)

  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        :confirm_complete_all,
        scene
      ),
      do: scene |> confirm(:all) |> held(coords)

  # Only the press: a held Enter must not answer twice. Enter presses the
  # ringed button (QA Q-022), which starts on Just this one.
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused: focused}}} = scene
      )
      when key in [:key_enter, :key_kpenter],
      do: press(scene, focused)

  # Tab, Shift+Tab, Left and Right move the ring, as in ConfirmDelete
  # (`Button.ring_move/4`). Only the press.
  def handle_input(
        {:key, {key, 1, mods}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      )
      when key in [:key_tab, :key_left, :key_right] do
    case Button.ring_move(button_ids(state), state.focused, key, mods) do
      nil -> {:noreply, scene}
      focused -> rerender(scene, %{state | focused: focused})
    end
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_complete_no, scene) do
    ViewStore.close_dialog()
    held({:noreply, scene}, coords)
  end

  # On the press, and not on the panel: see ConfirmDelete.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        :confirm_complete_scrim,
        scene
      ) do
    unless inside_panel?(scene.assigns.state, coords) or opening_press?(scene),
      do: ViewStore.close_dialog()

    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # The second press of the double-click that opened the dialog lands on the
  # scrim that has just unparked under the cursor; it is not a request to
  # close (QA B-154). Stamped when the dialog opens.
  defp opening_press?(%{assigns: %{opened_at: at}}),
    do: System.monotonic_time(:millisecond) - at < @double_click_ms

  defp opening_press?(_scene), do: false

  # An answer closes the dialog under the pointer, and the second press of a
  # double-click on it landed on the list row it had covered, opening that
  # TODO (QA B-332). The pointer is held there for the rest of the
  # double-click, as after a pick from a list.
  defp held({:noreply, scene}, coords), do: {:noreply, Dropdown.hold_after_pick(scene, coords)}

  defp inside_panel?(%{frame: frame, open?: open?} = state, {x, y}) do
    open? and
      (
        b = ModalShell.bounds(frame, panel(state))
        x >= b.x and x <= b.x + b.width and y >= b.y and y <= b.y + b.height
      )
  end

  defp press(scene, :confirm_complete_no) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  defp press(scene, :confirm_complete_all), do: confirm(scene, :all)
  defp press(scene, _one), do: confirm(scene, :one)

  # The target is read once, on open: another client may have deleted it
  # since, and an answer would write to the deleted record (QA B-397).
  defp confirm(%{assigns: %{state: %{todo: %{uuid: uuid} = todo}}} = scene, answer) do
    if gone?(uuid) do
      ViewStore.show_status("\"#{todo.title || "Untitled"}\" was deleted elsewhere", :warning)
      ViewStore.close_dialog()
      {:noreply, scene}
    else
      answer(scene, answer)
    end
  end

  defp confirm(scene, answer), do: answer(scene, answer)

  defp gone?(uuid) do
    case Scenic.PubSub.get(Sources.todos()) do
      %{all: all} -> not Enum.any?(all, &(&1.uuid == uuid))
      _no_snapshot -> false
    end
  end

  defp answer(scene, answer) do
    case {scene.assigns.state, answer} do
      {%{todo: nil}, _answer} ->
        :ok

      # `mark_complete`, not a toggle: if the TODO was finished elsewhere
      # while the question was up, the answer must not reopen it.
      {%{todo: todo, open: 0}, :one} ->
        TodoStore.mark_complete(todo.uuid)
        ViewStore.show_status("Completed \"#{todo.title || "Untitled"}\"")

      {%{todo: todo, open: open}, :one} ->
        TodoStore.mark_complete(todo.uuid)

        ViewStore.show_status(
          "Completed \"#{todo.title || "Untitled"}\"; #{count(open)} still open"
        )

      {%{todo: todo, open: open}, :all} ->
        TodoStore.complete_all(todo.uuid)
        ViewStore.show_status("Completed \"#{todo.title || "Untitled"}\" and #{count(open)}")
    end

    ViewStore.close_dialog()
    {:noreply, scene}
  end

  # The TODO, how many open TODOs sit below it at any depth (what Complete
  # all would finish with it), how many open TODOs it waits on, and how many
  # open TODOs outside it those subtasks wait on (QA B-369).
  defp target(view) do
    with uuid when is_binary(uuid) <- Map.get(view, :dialog_target),
         todos when is_map(todos) <- Scenic.PubSub.get(Sources.todos()),
         %{} = todo <- Enum.find(todos.all, &(&1.uuid == uuid)) do
      below = Subtasks.open_descendants(todos.all, uuid)

      {todo, length(below), length(Blockers.open_blockers(todos.all, todo)),
       below_blocked(todos.all, uuid, below)}
    else
      _nothing -> {nil, 0, 0, 0}
    end
  end

  # A blocker that Complete all finishes too (the TODO or another of its
  # subtasks) is not one they would still be waiting on.
  defp below_blocked(_all, _uuid, []), do: 0

  defp below_blocked(all, uuid, below) do
    finished = MapSet.new([uuid | Enum.map(below, & &1.uuid)])

    below
    |> Enum.flat_map(&Blockers.open_blockers(all, &1))
    |> Enum.reject(&(&1.uuid in finished))
    |> Enum.uniq_by(& &1.uuid)
    |> length()
  end

  # Complete all only when there are open subtasks for it to finish.
  defp button_ids(%{open: 0}), do: [:confirm_complete_no, :confirm_complete_one]
  defp button_ids(_state), do: @button_ids

  # The panel grows by `@line_step` for each line past the first.
  defp panel(state) do
    {w, h} = @panel
    {w, h + @line_step * max(length(reasons(state)) - 1, 0)}
  end

  # What it still has, a line each: subtasks, its blockers, then theirs.
  defp reasons(%{open: open, blocked: blocked} = state) do
    below_blocked = Map.get(state, :below_blocked, 0)

    [
      open > 0 && "It has #{subtasks(open)}.",
      blocked > 0 && "It's blocked by #{blockers(blocked)}.",
      below_blocked > 0 && "Its subtasks are blocked by #{blockers(below_blocked)}."
    ]
    |> Enum.filter(& &1)
  end

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # Parked, never emptied, for the reason in ConfirmDelete: same primitives,
  # same order, same keys whether open or not.
  defp render(%{frame: frame, todo: todo, open: open, open?: open?, focused: focused} = state) do
    offset = if open?, do: {0, 0}, else: {@parked, @parked}
    {ox, oy} = offset
    b = ModalShell.bounds(frame, panel(state))
    bounds = %{b | x: b.x + ox, y: b.y + oy}
    x = bounds.x + Theme.space(:lg)
    y = bounds.y + bounds.height - 52
    right = bounds.x + bounds.width - Theme.space(:lg)
    control_h = Theme.height(:control)
    two_way? = open == 0
    # Two answers sit where the right two of three do; Complete all is parked.
    all_x = if two_way?, do: @parked, else: right - 120
    one_w = if two_way?, do: 150, else: 140
    one_x = if two_way?, do: right - one_w, else: right - 270
    no_x = one_x - 100
    [first_line, second_line, third_line] = Enum.take(reasons(state) ++ ["", "", ""], 3)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :confirm_complete_scrim,
      fill: Theme.color(:scrim),
      input: [:cursor_button],
      translate: offset
    )
    |> ModalShell.panel(bounds, :confirm_complete_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text("Complete this TODO?",
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 44}
    )
    |> Scenic.Primitives.text(title_of(todo, bounds.width - Theme.space(:lg) * 2),
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text_muted),
      translate: {x, bounds.y + 76}
    )
    |> Scenic.Primitives.text(first_line,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 104}
    )
    |> Scenic.Primitives.text(second_line,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 128}
    )
    |> Scenic.Primitives.text(third_line,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 152}
    )
    |> Button.draw(
      id: :confirm_complete_no,
      label: "Cancel",
      at: {no_x, y},
      width: 90,
      height: control_h
    )
    |> Button.draw(
      id: :confirm_complete_one,
      label: if(two_way?, do: "Complete anyway", else: "Just this one"),
      at: {one_x, y},
      width: one_w,
      height: control_h,
      # Lit as the default answer: the ring starts here.
      variant: :primary
    )
    |> Button.draw(
      id: :confirm_complete_all,
      label: "Complete all",
      at: {all_x, y},
      width: 120,
      height: control_h
    )
    |> ring(
      Map.get(
        %{
          confirm_complete_no: {no_x, 90},
          confirm_complete_one: {one_x, one_w},
          confirm_complete_all: {all_x, 120}
        },
        focused
      ),
      y,
      control_h
    )
  end

  # Around the ringed button, drawn last and with no `input:`, so it never
  # takes the button's press (ConfirmDelete draws the same).
  defp ring(graph, nil, _y, _control_h), do: graph

  defp ring(graph, {x, width}, y, control_h) do
    Scenic.Primitives.rrect(graph, {width + 6, control_h + 6, Theme.radius() + 2},
      stroke: {2, Theme.color(:accent)},
      translate: {x - 3, y - 3}
    )
  end

  defp subtasks(1), do: "1 open subtask"
  defp subtasks(n), do: "#{n} open subtasks"

  defp blockers(1), do: "1 open TODO"
  defp blockers(n), do: "#{n} open TODOs"

  defp count(1), do: "1 subtask"
  defp count(n), do: "#{n} subtasks"

  defp title_of(nil, _width), do: "(no TODO)"
  defp title_of(%{title: nil}, _width), do: "Untitled"

  # Shortened to the panel with a "…", as the row and the details heading
  # are, never cut at a fixed count that reads as the whole title (QA B-121).
  defp title_of(%{title: title}, width) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)

    # `FontMetrics.shorten/5` keeps room for its "…" even when the text
    # fits, so a title exactly as wide as the line lost its last letter
    # (QA B-384).
    fits? = FontMetrics.width(title, size, metrics) <= width

    case not fits? and FontMetrics.shorten(title, width, size, metrics, terminator: "…") do
      false -> title
      ^title -> title
      # A cut at a space read "paper …", a gap before the "…" (QA B-255).
      shortened when is_binary(shortened) -> String.replace(shortened, ~r/\s+…$/u, "…")
      _unmeasurable -> String.slice(title, 0, 52)
    end
  end
end
