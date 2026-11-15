defmodule TodoMe.GUI.Components.HelpOverlay do
  @moduledoc """
  The keyboard-shortcut overlay, rendered straight from `TodoMe.GUI.Commands`.

  Nothing here is written by hand, which is the point: the same table drives
  the keymap, so a binding cannot exist without appearing here and a line here
  cannot describe a binding that does not exist. Four earlier iterations
  shipped affordances that dispatched nothing; this is the structural version
  of not doing that again.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.GUI.{Commands, Theme}
  alias TodoMe.RadixCache.{Sources, ViewStore}

  @line_height 22
  # A window too short for the panel packs the lines closer, down to this,
  # so the heading and the close hint stay inside it (QA B-314).
  @min_line_height 15
  # The heading above the lines and the close hint below them.
  @chrome_height 110
  # A press on the scrim this soon after opening is a double-click's second.
  @double_click_ms 500

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "HelpOverlay needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    open? = view.dialog == :help
    graph = render(frame, open?)
    scene = scene |> assign(frame: frame, open?: open?, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # Permanent layer; see the note in NewTodoDialog.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    open? = view.dialog == :help

    if open? == scene.assigns.open? do
      {:noreply, scene}
    else
      graph = render(scene.assigns.frame, open?)

      scene =
        if open?, do: assign(scene, opened_at: System.monotonic_time(:millisecond)), else: scene

      {:noreply, scene |> assign(open?: open?, graph: graph) |> push_graph(graph)}
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    graph = render(frame, scene.assigns.open?)
    {:noreply, scene |> assign(frame: frame, graph: graph) |> push_graph(graph)}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  # On the **press**, not the release. `AGENTS.md` says the press is the event
  # delivered to the primitive under the cursor, and mixing the two conventions
  # is what made the New TODO button look broken: the tools bar opened this
  # dialog on the press, the scrim unparked under the cursor, and the release
  # of that very same click landed on the scrim and closed it again. The
  # dialog opened and shut inside one click, so the button "did nothing" — by
  # mouse only, which is why pressing `n` always worked and no spex that used
  # the keyboard could see it.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, _context, scene) do
    unless opening_press?(scene), do: ViewStore.close_dialog()
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # The second press of the double-click that opened the dialog lands on the
  # scrim that has just unparked under the cursor; it is not a request to
  # close (QA B-154). Stamped when the dialog opens.
  defp opening_press?(%{assigns: %{opened_at: at}}),
    do: System.monotonic_time(:millisecond) - at < @double_click_ms

  defp opening_press?(_scene), do: false

  @impl GenServer
  def handle_cast(_message, scene), do: {:noreply, scene}

  defp render(_frame, false), do: Graph.build()

  defp render(frame, true) do
    lines = Commands.shortcut_lines()
    {line_height, font_size} = line_metrics(frame, length(lines))
    height = length(lines) * line_height + @chrome_height
    bounds = ModalShell.bounds(frame, {520, height})
    x = bounds.x + Theme.space(:lg)

    Graph.build()
    |> ModalShell.overlay(frame, :help_scrim, fill: Theme.color(:scrim))
    |> ModalShell.panel(bounds, :help_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text("Keyboard shortcuts",
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 40}
    )
    |> shortcut_lines(lines, x, bounds.y + 76, line_height, font_size)
    |> Scenic.Primitives.text("esc or click to close",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, bounds.y + bounds.height - 20}
    )
  end

  defp shortcut_lines(graph, lines, x, y, line_height, font_size) do
    lines
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {line, index}, acc ->
      Scenic.Primitives.text(acc, line,
        font: Theme.font_name(),
        font_size: font_size,
        fill: Theme.color(:text),
        translate: {x, y + index * line_height}
      )
    end)
  end

  # In an 800×500 window the 572-px panel ran off both edges: the heading
  # was cut and "esc or click to close" was drawn below the window (QA
  # B-314). The lines close up to fit, with the smaller face once they are
  # too tight for the label one.
  defp line_metrics(frame, count) do
    room = frame.size.height - Theme.space(:sm) * 2 - @chrome_height
    line_height = (room / max(count, 1)) |> floor() |> min(@line_height) |> max(@min_line_height)
    font = if line_height >= 17, do: :label, else: :small
    {line_height, Theme.font_size(font)}
  end
end
