defmodule TodoMe.GUI.Components.ConfirmDelete do
  @moduledoc """
  Confirmation before deleting the open TODO.

  Delete is the one action here that a user cannot undo from inside the app
  (the record is soft-deleted in the memex, but nothing in TodoMe brings it
  back), so it asks first. The TODO's title is in the question, because
  "delete this?" is not a question anyone can answer.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.ModalShell
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @panel {480, 180}

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ConfirmDelete needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{frame: frame, todo: target()}
    graph = render(state)
    {:ok, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast(_message, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_event({:click, :confirm_delete_yes}, _from, scene) do
    case scene.assigns.state.todo do
      nil ->
        :ok

      todo ->
        TodoStore.delete_todo(todo.uuid)
        ViewStore.close_details()
        ViewStore.show_status("Deleted \"#{todo.title}\"")
    end

    ViewStore.close_dialog()
    {:halt, scene}
  end

  def handle_event({:click, :confirm_delete_no}, _from, scene) do
    ViewStore.close_dialog()
    {:halt, scene}
  end

  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}
  def handle_event(_event, _from, scene), do: {:halt, scene}

  @impl Scenic.Scene
  def handle_input({:cursor_button, {:btn_left, 0, _mods, _coords}}, :confirm_scrim, scene) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # The dialog reads the target once, at init. If the collection changes while
  # it is open, the question the user answered stays the question that gets
  # acted on.
  defp target do
    with view when is_map(view) <- Scenic.PubSub.get(Sources.view()),
         uuid when is_binary(uuid) <- view.selected_uuid,
         todos when is_map(todos) <- Scenic.PubSub.get(Sources.todos()) do
      Enum.find(todos.all, &(&1.uuid == uuid))
    else
      _nothing_selected -> nil
    end
  end

  defp render(%{frame: frame, todo: todo}) do
    bounds = ModalShell.bounds(frame, @panel)
    x = bounds.x + Theme.space(:lg)
    control_h = Theme.height(:control)

    Graph.build()
    |> ModalShell.overlay(frame, :confirm_scrim, fill: Theme.color(:scrim))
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
    |> Scenic.Primitives.text(title_of(todo),
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text_muted),
      translate: {x, bounds.y + 76}
    )
    |> Scenic.Components.button("Keep",
      id: :confirm_delete_no,
      width: 100,
      height: control_h,
      theme: %{
        text: Theme.color(:text),
        background: Theme.color(:surface_raised),
        border: Theme.color(:border),
        active: Theme.color(:cursor),
        thumb: Theme.color(:accent)
      },
      t: {bounds.x + bounds.width - 230, bounds.y + bounds.height - 52}
    )
    |> Scenic.Components.button("Delete",
      id: :confirm_delete_yes,
      width: 100,
      height: control_h,
      theme: %{
        text: Theme.color(:text),
        background: Theme.color(:overdue),
        border: Theme.color(:error),
        active: Theme.color(:error),
        thumb: Theme.color(:error)
      },
      t: {bounds.x + bounds.width - 120, bounds.y + bounds.height - 52}
    )
  end

  defp title_of(nil), do: "(no TODO selected)"
  defp title_of(%{title: nil}), do: "Untitled"
  defp title_of(%{title: title}), do: String.slice(title, 0, 52)
end
