defmodule TodoMe.GUI.Components.ConfirmDelete do
  @moduledoc """
  Confirmation before deleting the open TODO.

  Delete is the one action here that a user cannot undo from inside the app
  (the record is soft-deleted in the memex, but nothing in TodoMe brings it
  back), so it asks first. The TODO's title is in the question, because
  "delete this?" is not a question anyone can answer.

  A TODO with subtasks gets a third line and a third button (INBOX U-008
  item 7, QA B-076 piece 3b): **Delete all** takes the whole subtree, and
  **Just this one** moves the TODO's children up to its own parent first.
  Enter is Just this one, the narrow answer, so the keyboard can never take
  a subtree without the user seeing which button they pressed.

  A TODO that open TODOs wait on says how many (INBOX U-011, QA B-275
  piece 6): "It blocks 2 open TODOs." Deleting it leaves their links in
  storage; they just stop counting it.

  Tab and Shift+Tab move a ring across the buttons and Enter presses the
  ringed one (QA Q-022). The ring starts on Delete, or on Just this one when
  there are subtasks, so a bare Enter answers as it always did. Which button
  is ringed is this dialog's alone, so it stays here, out of the stores.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.GUI.Theme
  alias TodoMe.Core.{Blockers, Subtasks}
  alias TodoMe.GUI.Widgets.{Button, Dropdown}
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @panel {480, 180}

  # Taller by this for each counted line past the first.
  @line_step 28

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000

  # A press on the scrim this soon after opening is a double-click's second.
  @double_click_ms 500

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ConfirmDelete needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    open? = view.dialog == :confirm_delete

    {todo, below, deep?, blocks, below_blocks} =
      if open?, do: target(), else: {nil, 0, false, 0, 0}

    state = %{
      frame: frame,
      todo: todo,
      below: below,
      deep?: deep?,
      blocks: blocks,
      below_blocks: below_blocks,
      open?: open?,
      focused: first_focus(below)
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # Permanent layer; see the note in NewTodoDialog. The target is read once,
  # when the dialog opens, so the question the user answered stays the question
  # that gets acted on even if the collection changes underneath.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    open? = view.dialog == :confirm_delete
    state = scene.assigns.state

    cond do
      open? and not state.open? ->
        # Enter answers Delete, so the keyboard can finish what `x` began
        # (QA B-039). Esc is the root's, and closes the dialog: Keep.
        request_input(scene, [:key])
        {todo, below, deep?, blocks, below_blocks} = target()
        scene = assign(scene, opened_at: System.monotonic_time(:millisecond))

        rerender(scene, %{
          state
          | open?: true,
            todo: todo,
            below: below,
            deep?: deep?,
            blocks: blocks,
            below_blocks: below_blocks,
            focused: first_focus(below)
        })

      state.open? and not open? ->
        unrequest_input(scene, [:key])

        rerender(scene, %{
          state
          | open?: false,
            todo: nil,
            below: 0,
            deep?: false,
            blocks: 0,
            below_blocks: 0
        })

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
  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}
  def handle_event(_event, _from, scene), do: {:halt, scene}

  @impl Scenic.Scene
  def handle_input({:key, _key}, _context, %{assigns: %{host_keys?: false}} = scene),
    do: {:noreply, scene}

  # Just after a mouse answer every press arrives captured: see `held/2`.
  def handle_input({:cursor_button, press}, _context, %{assigns: %{pick_hold: {_, _}}} = scene),
    do: {:noreply, Dropdown.held_press(scene, press)}

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_delete_yes, scene),
    do: scene |> confirm(:one) |> held(coords)

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_delete_one, scene),
    do: scene |> confirm(:one) |> held(coords)

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_delete_all, scene),
    do: scene |> confirm(:all) |> held(coords)

  # Only the press: a held Enter must not answer twice.
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused: focused}}} = scene
      )
      when key in [:key_enter, :key_kpenter],
      do: press(scene, focused)

  # Only the press: a held Tab would spin the ring past the button it meant.
  # Tab, Shift+Tab, Left and Right (`Button.ring_move/4`).
  def handle_input(
        {:key, {key, 1, mods}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      )
      when key in [:key_tab, :key_left, :key_right] do
    case Button.ring_move(button_ids(state.below), state.focused, key, mods) do
      nil -> {:noreply, scene}
      focused -> rerender(scene, %{state | focused: focused})
    end
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_delete_no, scene) do
    ViewStore.close_dialog()
    held({:noreply, scene}, coords)
  end

  # On the **press**, not the release. `AGENTS.md` says the press is the event
  # delivered to the primitive under the cursor, and mixing the two conventions
  # is what made the New TODO button look broken: the tools bar opened this
  # dialog on the press, the scrim unparked under the cursor, and the release
  # of that very same click landed on the scrim and closed it again. The
  # dialog opened and shut inside one click, so the button "did nothing" — by
  # mouse only, which is why pressing `n` always worked and no spex that used
  # the keyboard could see it.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :confirm_scrim, scene) do
    # Same panel guard as NewTodoDialog: the scrim runs under the panel too,
    # and a click on the panel body must not dismiss the question.
    unless inside_panel?(scene.assigns.state, coords) or opening_press?(scene),
      do: ViewStore.close_dialog()

    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp inside_panel?(%{frame: frame, open?: open?} = state, {x, y}) do
    open? and
      (
        b = ModalShell.bounds(frame, panel(state))
        x >= b.x and x <= b.x + b.width and y >= b.y and y <= b.y + b.height
      )
  end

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

  defp press(scene, :confirm_delete_no) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  defp press(scene, :confirm_delete_all), do: confirm(scene, :all)
  defp press(scene, _one), do: confirm(scene, :one)

  # Left to right, as drawn; the first focus is the answer Enter always gave.
  defp button_ids(0), do: [:confirm_delete_no, :confirm_delete_yes]
  defp button_ids(_below), do: [:confirm_delete_no, :confirm_delete_one, :confirm_delete_all]

  defp first_focus(0), do: :confirm_delete_yes
  defp first_focus(_below), do: :confirm_delete_one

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

      # Counted as childless when it opened, but another client may have
      # added a subtask since: the narrow delete moves any up a level rather
      # than leave it pointing at a deleted parent (QA B-319).
      {%{todo: todo, below: 0}, _answer} ->
        TodoStore.delete_keeping_children(todo.uuid)
        ViewStore.close_details()
        ViewStore.show_status("Deleted \"#{todo.title || "Untitled"}\"")

      # Every TODO below it moves up a level, grandchildren too: one is
      # singular, as the question's "It has 1 subtask." (QA B-441).
      {%{todo: todo, below: below}, :one} ->
        TodoStore.delete_keeping_children(todo.uuid)
        ViewStore.close_details()
        moved = if below == 1, do: "its subtask", else: "its subtasks"

        ViewStore.show_status(
          "Deleted \"#{todo.title || "Untitled"}\"; #{moved} moved up a level"
        )

      {%{todo: todo, below: below}, :all} ->
        TodoStore.delete_all(todo.uuid)
        ViewStore.close_details()
        ViewStore.show_status("Deleted \"#{todo.title || "Untitled"}\" and #{subtasks(below)}")
    end

    ViewStore.close_dialog()
    {:noreply, scene}
  end

  # The TODO, and how many TODOs sit below it at any depth: what Delete all
  # would take with it. `x` on a TODO that isn't open names it as the dialog's
  # target (QA B-092); otherwise it is the open one. `deep?` says that count
  # reaches past its own children, which the pane's "N of M done" counts, so
  # the question can say so (QA Q-029, B-167). `blocks` counts the open TODOs
  # waiting on it (QA B-275); `below_blocks` the open TODOs outside the
  # subtree waiting on one of its subtasks, which Delete all ends too (B-303).
  defp target do
    with view when is_map(view) <- Scenic.PubSub.get(Sources.view()),
         uuid when is_binary(uuid) <- Map.get(view, :dialog_target) || view.selected_uuid,
         todos when is_map(todos) <- Scenic.PubSub.get(Sources.todos()),
         %{} = todo <- Enum.find(todos.all, &(&1.uuid == uuid)) do
      below = Subtasks.descendants(todos.all, uuid)

      blocks =
        Enum.count(Blockers.blocks(todos.all, uuid), &(&1.status not in ["done", "cancelled"]))

      {todo, length(below), length(below) > length(Subtasks.children(todos.all, uuid)), blocks,
       below_blocks(todos.all, uuid, below)}
    else
      _nothing_selected -> {nil, 0, false, 0, 0}
    end
  end

  defp below_blocks(_all, _uuid, []), do: 0

  defp below_blocks(all, uuid, below) do
    gone = MapSet.new([uuid | Enum.map(below, & &1.uuid)])

    below
    |> Enum.flat_map(&Blockers.blocks(all, &1.uuid))
    |> Enum.reject(&(&1.uuid in gone or &1.status in ["done", "cancelled"]))
    |> Enum.uniq_by(& &1.uuid)
    |> length()
  end

  # The panel grows by `@line_step` for each line past the first.
  defp panel(state) do
    {w, h} = @panel
    {w, h + @line_step * max(length(lines(state)) - 1, 0)}
  end

  # The counted lines under the title, top to bottom.
  defp lines(%{below: below, deep?: deep?, blocks: blocks} = state) do
    counting = if deep?, do: ", counting theirs", else: ""

    [
      below > 0 && "It has #{subtasks(below)}#{counting}.",
      blocks > 0 && "It blocks #{open_todos(blocks)}.",
      Map.get(state, :below_blocks, 0) > 0 &&
        "Its subtasks block #{open_todos(state.below_blocks)}."
    ]
    |> Enum.filter(& &1)
  end

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # Same parking as `NewTodoDialog`, and for the same reason: an empty graph
  # would shut down both buttons, and a close landing during one of their
  # inits is the crash. Same primitives, same order, same keys.
  defp render(%{frame: frame, todo: todo, below: below, open?: open?} = state) do
    offset = if open?, do: {0, 0}, else: {@parked, @parked}
    {ox, oy} = offset
    b = ModalShell.bounds(frame, panel(state))
    bounds = %{b | x: b.x + ox, y: b.y + oy}
    x = bounds.x + Theme.space(:lg)
    control_h = Theme.height(:control)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :confirm_scrim,
      fill: Theme.color(:scrim),
      input: [:cursor_button],
      translate: offset
    )
    |> ModalShell.panel(bounds, :confirm_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text("Delete this TODO?",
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
    |> count_lines(bounds, lines(state))
    |> buttons(buttons(bounds, below), state.focused, {bounds.y + bounds.height - 52, control_h})
  end

  # Each line 24 px below the last, from where the subtasks line always sat.
  defp count_lines(graph, bounds, lines) do
    lines
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {line, i}, graph ->
      Scenic.Primitives.text(graph, line,
        font: Theme.font_name(),
        font_size: Theme.font_size(:label),
        fill: Theme.color(:text),
        translate: {bounds.x + Theme.space(:lg), bounds.y + 104 + 24 * i}
      )
    end)
  end

  # `{id, label, x, width, variant}`, in `button_ids/1`'s order.
  defp buttons(bounds, 0) do
    right = bounds.x + bounds.width

    [
      {:confirm_delete_no, "Keep", right - 230, 100, :default},
      {:confirm_delete_yes, "Delete", right - 120, 100, :danger}
    ]
  end

  defp buttons(bounds, _below) do
    right = bounds.x + bounds.width - Theme.space(:lg)

    [
      {:confirm_delete_no, "Keep", right - 370, 90, :default},
      {:confirm_delete_one, "Just this one", right - 270, 140, :danger},
      {:confirm_delete_all, "Delete all", right - 120, 120, :danger}
    ]
  end

  # The ring has no `input:`, so it never takes a press from the button
  # inside it.
  defp buttons(graph, buttons, focused, {y, control_h}) do
    Enum.reduce(buttons, graph, fn {id, label, x, width, variant}, graph ->
      graph =
        Button.draw(graph,
          id: id,
          label: label,
          at: {x, y},
          width: width,
          height: control_h,
          variant: variant
        )

      if id == focused,
        do:
          Scenic.Primitives.rrect(graph, {width + 6, control_h + 6, Theme.radius() + 2},
            stroke: {2, Theme.color(:accent)},
            translate: {x - 3, y - 3}
          ),
        else: graph
    end)
  end

  defp open_todos(1), do: "1 open TODO"
  defp open_todos(n), do: "#{n} open TODOs"

  defp subtasks(1), do: "1 subtask"
  defp subtasks(n), do: "#{n} subtasks"

  defp title_of(nil, _width), do: "(no TODO selected)"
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
