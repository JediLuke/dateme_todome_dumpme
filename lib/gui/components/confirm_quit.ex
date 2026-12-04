defmodule TodoMe.GUI.Components.ConfirmQuit do
  @moduledoc """
  "Quit TodoMe?": the window's × found text nobody saved (QA B-434, Luke's
  answer to old Q-075). `TodoMe.GUI.CloseGuard` holds the close and opens
  this.

  **Keep editing** (Enter, Esc) puts back what the question covered: the
  editor, the half-typed subtask, the New TODO dialog, each with its text.
  **Quit anyway** quits and saves nothing. A second × while this is up
  quits too (`CloseGuard`), so the window can always be shut.

  The same panel also asks **"Discard your edit?"** when Esc or Cancel
  meets a changed draft in the details editor (`ViewStore.ask_discard_edit/0`,
  Merlinex M-432): Keep editing (Enter, Esc) gives the editor its keyboard
  back, **Discard** closes the editor and saves nothing.

  The same panel, scrim and button ring as `ConfirmDelete`. The ring starts
  on Keep editing, so a bare Enter never throws anything away.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.GUI.{CloseGuard, Theme}
  alias TodoMe.GUI.Widgets.{Button, Dropdown}
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @panel {520, 180}

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000

  # The two questions this panel asks, by the view's `dialog`.
  @kinds [:confirm_quit, :confirm_discard_edit]

  @buttons %{
    confirm_quit: [:confirm_quit_keep, :confirm_quit_quit],
    confirm_discard_edit: [:confirm_discard_keep, :confirm_discard_discard]
  }

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ConfirmQuit needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    kind = kind(view)
    open? = kind != nil
    state = %{frame: frame, open?: open?, kind: kind, line: line(kind, view), focused: keep(kind)}

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    # Added with the question already up (Merlinex shows its Todos view and
    # asks in one go, M-381): take the keys now, since no publish will say
    # it opened, or Enter and Tab reach nobody.
    if open?, do: request_input(scene, [:key])
    {:ok, scene}
  end

  # Permanent layer, as `ConfirmDelete`. The line is read once, when the
  # question opens.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    kind = kind(view)
    open? = kind != nil
    state = scene.assigns.state

    cond do
      open? and not state.open? ->
        request_input(scene, [:key])
        rerender(scene, %{state | open?: true, kind: kind, line: line(kind, view), focused: keep(kind)})

      # The window's × over "Discard your edit?", and Keep editing back.
      open? and kind != state.kind ->
        rerender(scene, %{state | kind: kind, line: line(kind, view), focused: keep(kind)})

      state.open? and not open? ->
        unrequest_input(scene, [:key])
        rerender(scene, %{state | open?: false, kind: nil, line: nil})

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
        id,
        %{assigns: %{state: %{open?: true, kind: kind}}} = scene
      ) do
    if id in @buttons[kind], do: held(press(scene, id), coords), else: {:noreply, scene}
  end

  # Only the press: a held Enter must not answer twice.
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused: focused}}} = scene
      )
      when key in [:key_enter, :key_kpenter],
      do: press(scene, focused)

  # Tab, Shift+Tab, Left and Right move the ring, as on Merlinex's river
  # prompts and ConfirmDelete (`Button.ring_move/4`; Merlinex M-434, QA
  # F-347: Right + Enter answered Keep editing here). Only the press.
  def handle_input(
        {:key, {key, 1, mods}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      )
      when key in [:key_tab, :key_left, :key_right] do
    case Button.ring_move(@buttons[state.kind], state.focused, key, mods) do
      nil -> {:noreply, scene}
      focused -> rerender(scene, %{state | focused: focused})
    end
  end

  # A press on the scrim is not an answer: the question stays until it is
  # answered, since a stray click must neither quit nor hide it.
  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp press(scene, :confirm_quit_quit) do
    CloseGuard.quit(0)
    {:noreply, scene}
  end

  defp press(scene, :confirm_discard_discard) do
    ViewStore.discard_edit()
    # A refused Save's "Title can't be blank" was about the edit thrown away
    # here, so it goes with it, as Esc on an unchanged draft (QA B-293).
    TodoStore.dismiss_error()
    {:noreply, scene}
  end

  defp press(scene, _keep) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  # The answer closes the panel under the pointer: the rest of a
  # double-click must not land on what it covered (as `ConfirmDelete`).
  defp held({:noreply, scene}, coords), do: {:noreply, Dropdown.hold_after_pick(scene, coords)}

  defp kind(%{dialog: dialog}) when dialog in @kinds, do: dialog
  defp kind(_view), do: nil

  defp keep(:confirm_discard_edit), do: :confirm_discard_keep
  defp keep(_quit), do: :confirm_quit_keep

  defp line(nil, _view), do: nil
  defp line(:confirm_discard_edit, view), do: [pane_line(view)]

  # One sentence per cause, the pane's first (design/confirms/quit.md §2).
  defp line(:confirm_quit, view) do
    [
      if(Map.get(view, :pane_unsaved?, false), do: pane_line(view)),
      if(Map.get(view, :new_todo_unsaved?, false), do: "Your draft in New TODO isn't saved.")
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp pane_line(view) do
    back = Map.get(view, :quit_return) || %{}

    what =
      cond do
        Map.get(view, :editing?, false) -> "Your edit to"
        Map.get(back, :focus) == :subtask -> "Your new subtask for"
        true -> "Your change to"
      end

    with uuid when is_binary(uuid) <- Map.get(view, :selected_uuid),
         %{all: all} <- Scenic.PubSub.get(Sources.todos()),
         %{} = todo <- Enum.find(all, &(&1.uuid == uuid)) do
      {:quoted, ~s(#{what} "), todo.title || "Untitled", ~s(" isn't saved.)}
    else
      _no_todo -> "#{what} the open TODO isn't saved."
    end
  end

  # Always two text primitives, empty when unused: a parked layer keeps
  # the same primitives in the same order.
  defp body_lines(graph, lines, x, bounds) do
    width = bounds.width - Theme.space(:lg) * 2

    lines
    |> Enum.concat(["", ""])
    |> Enum.take(2)
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {text, i}, graph ->
      Scenic.Primitives.text(graph, fit_line(text, width),
        font: Theme.font_name(),
        font_size: Theme.font_size(:label),
        fill: Theme.color(:text_muted),
        translate: {x, bounds.y + 76 + i * 20}
      )
    end)
  end

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # Parked rather than emptied, as `ConfirmDelete`: same primitives, same
  # order, same keys.
  defp render(%{frame: frame, open?: open?} = state) do
    offset = if open?, do: {0, 0}, else: {@parked, @parked}
    {ox, oy} = offset
    b = ModalShell.bounds(frame, @panel)
    bounds = %{b | x: b.x + ox, y: b.y + oy}
    x = bounds.x + Theme.space(:lg)
    control_h = Theme.height(:control)
    right = bounds.x + bounds.width

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :confirm_quit_scrim,
      fill: Theme.color(:scrim),
      input: [:cursor_button],
      translate: offset
    )
    |> ModalShell.panel(bounds, :confirm_quit_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text(heading(state.kind),
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 44}
    )
    |> body_lines(state.line || [], x, bounds)
    |> buttons(
      button_row(state.kind, right),
      state.focused,
      {bounds.y + bounds.height - 52, control_h}
    )
  end

  defp heading(:confirm_discard_edit), do: "Discard your edit?"
  defp heading(_quit), do: "Quit TodoMe?"

  defp button_row(:confirm_discard_edit, right) do
    [
      {:confirm_discard_keep, "Keep editing", right - 310, 150, :default},
      {:confirm_discard_discard, "Discard", right - 150, 130, :danger}
    ]
  end

  defp button_row(_quit, right) do
    [
      {:confirm_quit_keep, "Keep editing", right - 310, 150, :default},
      {:confirm_quit_quit, "Quit anyway", right - 150, 130, :danger}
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

  @doc false
  # A line naming a TODO is `{:quoted, before, title, after}`: a long title
  # is cut with a "…" inside its quotes, so the sentence's end (` isn't
  # saved.`, what is wrong) stays whole (Merlinex M-434, QA F-347: a 31
  # character title read `…isn't sav…`). Any other line is cut at its end.
  def fit_line({:quoted, before, title, rest}, width) do
    before <> shorten(title, width - measure(before <> rest)) <> rest
  end

  def fit_line(text, width) when is_binary(text), do: shorten(text, width)

  defp measure(text) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  # As ConfirmDelete's `title_of/2`: whole when it fits (`shorten/5` keeps
  # room for its "…" even then, QA B-384), and no gap before the "…" (QA
  # B-255).
  defp shorten(text, width) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)

    case measure(text) <= width do
      true ->
        text

      false ->
        FontMetrics.shorten(text, width, size, metrics, terminator: "…")
        |> String.replace(~r/\s+…$/u, "…")
    end
  end
end
