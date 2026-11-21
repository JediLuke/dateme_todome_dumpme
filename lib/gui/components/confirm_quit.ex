defmodule TodoMe.GUI.Components.ConfirmQuit do
  @moduledoc """
  "Quit TodoMe?": the window's × found text nobody saved (QA B-434, Luke's
  answer to old Q-075). `TodoMe.GUI.CloseGuard` holds the close and opens
  this.

  **Keep editing** (Enter, Esc) puts back what the question covered: the
  editor, the half-typed subtask, the New TODO dialog, each with its text.
  **Quit anyway** quits and saves nothing. A second × while this is up
  quits too (`CloseGuard`), so the window can always be shut.

  The same panel, scrim and button ring as `ConfirmDelete`. The ring starts
  on Keep editing, so a bare Enter never throws anything away.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.GUI.{CloseGuard, Theme}
  alias TodoMe.GUI.Widgets.{Button, Dropdown}
  alias TodoMe.RadixCache.{Sources, ViewStore}

  @panel {520, 180}

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000

  @buttons [:confirm_quit_keep, :confirm_quit_quit]

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ConfirmQuit needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    open? = view.dialog == :confirm_quit
    state = %{frame: frame, open?: open?, line: line(open?, view), focused: :confirm_quit_keep}

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # Permanent layer, as `ConfirmDelete`. The line is read once, when the
  # question opens.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    open? = view.dialog == :confirm_quit
    state = scene.assigns.state

    cond do
      open? and not state.open? ->
        request_input(scene, [:key])

        rerender(scene, %{
          state
          | open?: true,
            line: line(true, view),
            focused: :confirm_quit_keep
        })

      state.open? and not open? ->
        unrequest_input(scene, [:key])
        rerender(scene, %{state | open?: false, line: nil})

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

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast(_message, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_event(_event, _from, scene), do: {:halt, scene}

  @impl Scenic.Scene
  # Just after a mouse answer every press arrives captured: see `held/2`.
  def handle_input({:cursor_button, press}, _context, %{assigns: %{pick_hold: {_, _}}} = scene),
    do: {:noreply, Dropdown.held_press(scene, press)}

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, id, scene)
      when id in @buttons,
      do: held(press(scene, id), coords)

  # Only the press: a held Enter must not answer twice.
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused: focused}}} = scene
      )
      when key in [:key_enter, :key_kpenter],
      do: press(scene, focused)

  def handle_input(
        {:key, {:key_tab, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      ) do
    [other] = @buttons -- [state.focused]
    rerender(scene, %{state | focused: other})
  end

  # A press on the scrim is not an answer: the question stays until it is
  # answered, since a stray click must neither quit nor hide it.
  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp press(scene, :confirm_quit_quit) do
    CloseGuard.quit(0)
    {:noreply, scene}
  end

  defp press(scene, _keep) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  # The answer closes the panel under the pointer: the rest of a
  # double-click must not land on what it covered (as `ConfirmDelete`).
  defp held({:noreply, scene}, coords), do: {:noreply, Dropdown.hold_after_pick(scene, coords)}

  defp line(false, _view), do: nil

  defp line(true, view) do
    with uuid when is_binary(uuid) <- Map.get(view, :selected_uuid),
         %{all: all} <- Scenic.PubSub.get(Sources.todos()),
         %{} = todo <- Enum.find(all, &(&1.uuid == uuid)) do
      ~s(Your edit to "#{todo.title || "Untitled"}" isn't saved.)
    else
      _no_todo -> "Your edit isn't saved."
    end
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
    |> Scenic.Primitives.text("Quit TodoMe?",
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 44}
    )
    |> Scenic.Primitives.text(shorten(state.line || "", bounds.width - Theme.space(:lg) * 2),
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text_muted),
      translate: {x, bounds.y + 76}
    )
    |> buttons(
      [
        {:confirm_quit_keep, "Keep editing", right - 310, 150, :default},
        {:confirm_quit_quit, "Quit anyway", right - 150, 130, :danger}
      ],
      state.focused,
      {bounds.y + bounds.height - 52, control_h}
    )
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

  # A long title is cut to the panel with a "…" before the closing quote's
  # sentence would run off it.
  defp shorten(text, width) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)

    if FontMetrics.width(text, size, metrics) <= width,
      do: text,
      else: FontMetrics.shorten(text, width, size, metrics, terminator: "…")
  end
end
