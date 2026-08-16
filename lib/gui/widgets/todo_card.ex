defmodule TodoMe.GUI.Widgets.TodoCard do
  @moduledoc "Clickable visual card for a Memelex TODO TidBit."

  use Scenic.Component

  alias TodoMe.Core.{Colors, Dates, Query}
  alias TodoMe.GUI.Widgets.{PriorityBadge, StatusPill}

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}, tidbit: %Memelex.TidBit{}} = data), do: {:ok, data}

  @impl Scenic.Scene
  def init(scene, args, _opts) do
    args = Map.put_new(args, :selected?, false)
    graph = render(Scenic.Graph.build(), args)

    scene =
      scene
      |> assign(graph: graph, frame: args.frame, tidbit: args.tidbit)
      |> push_graph(graph)

    {:ok, scene}
  end

  # Intentionally no draw/2: VerticalList must create a component process so
  # cursor input and click propagation remain live.
  def render(graph, %{frame: frame, tidbit: %Memelex.TidBit{} = tidbit} = args) do
    selected? = Map.get(args, :selected?, false)
    stroke = if selected?, do: {4, TodoMe.GUI.Theme.color(:selected)}, else: {2, :blue}
    priority = Query.int_priority(tidbit)
    status = Colors.effective_status(tidbit)

    Scenic.Primitives.group(
      graph,
      fn g ->
        g
        |> Scenic.Primitives.rect(frame.size.box, fill: Colors.card_fill(tidbit), stroke: stroke)
        |> Scenic.Primitives.text(tidbit.title || "Untitled",
          font_size: 18,
          font: :ibm_plex_mono,
          fill: :black,
          translate: {8, 21}
        )
        |> PriorityBadge.draw(%{priority: priority, at: {frame.size.width - 70, 5}})
        |> StatusPill.draw(%{status: status, at: {8, 31}})
        |> Scenic.Primitives.text(tags_label(tidbit),
          font_size: 12,
          font: :ibm_plex_mono,
          fill: :dark_slate_gray,
          translate: {105, 47}
        )
        |> Scenic.Primitives.text(date_label(tidbit),
          font_size: 12,
          font: :ibm_plex_mono,
          fill: :dark_slate_gray,
          translate: {frame.size.width - 190, 47}
        )
      end,
      translate: frame.pin.point,
      id: {:todo_card, tidbit.uuid},
      input: [:cursor_button]
    )
  end

  @impl Scenic.Scene
  def handle_input({:cursor_button, {:btn_left, 0, [], click_coords}}, _context, scene) do
    if ScenicWidgets.Utils.inside?(click_coords, Scenic.Graph.bounds(scene.assigns.graph)) do
      cast_parent(scene, {:click, scene.assigns.tidbit})
    end

    {:noreply, scene}
  end

  def handle_input({:cursor_button, _}, _context, scene), do: {:noreply, scene}

  defp tags_label(tidbit) do
    tidbit.tags
    |> List.wrap()
    |> Enum.reject(&(&1 in ["TODO", "#TODO"]))
    |> Enum.take(3)
    |> Enum.map_join(" ", fn tag -> if String.starts_with?(tag, "#"), do: tag, else: "##{tag}" end)
  end

  defp date_label(tidbit) do
    case Dates.action_date(tidbit) |> Dates.to_date() do
      %Date{} = date -> "Due #{Date.to_iso8601(date)}"
      nil -> ""
    end
  end
end
