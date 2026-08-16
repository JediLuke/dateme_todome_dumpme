defmodule TodoMe.GUI.Components.NewTodoDialog do
  @moduledoc """
  The create-a-TODO modal.

  **It owns its own draft.** That is the whole design. In pass 1 the draft
  lived in `ViewStore`, so every keystroke published a view snapshot, which
  rebuilt the root graph, which recreated this dialog's text fields — and
  because the dialog was never given a deletable id, the old copies stayed
  alive underneath (`DEEP_DIVE.md` D1/D2). Typing "Probe" produced "P".

  A draft has exactly one consumer and no meaning outside this component, so
  it stays here and only the finished form crosses the store line. The store
  validates it again anyway: a store that trusts its callers is one careless
  caller away from bad data.

  Layout and chrome come from `ScenicWidgets.ModalShell`, the same helper
  quillex's dialogs use, so centring, dimming and the click shield behave the
  same across the family.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.{ModalShell, TextField}
  alias ScenicWidgets.SpareParts.LukesDropDown
  alias TodoMe.Core.{Status, Validate}
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @panel {560, 400}
  @priorities [
    {"No priority", nil},
    {"P1 — now", 1},
    {"P2", 2},
    {"P3", 3},
    {"P5", 5},
    {"P8", 8},
    {"P13 — someday", 13}
  ]

  @empty_draft %{title: "", description: "", priority: nil, status: nil}

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "NewTodoDialog needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    state = %{frame: frame, draft: @empty_draft, error: nil, open?: view.dialog == :new_todo}
    graph = render(state)

    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # The dialog is a permanent layer: it is created once and decides for itself
  # whether to draw. Opening it therefore costs no component churn, and
  # pressing Escape immediately after opening cannot kill a half-initialised
  # button — which is exactly what destroying it used to do.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    open? = view.dialog == :new_todo
    was_open? = scene.assigns.state.open?

    cond do
      open? and not was_open? ->
        # A fresh draft every time it opens: a dialog that remembers the last
        # abandoned attempt is a dialog that creates the wrong TODO.
        state = %{scene.assigns.state | open?: true, draft: @empty_draft, error: nil}
        {:noreply, updated} = rerender(scene, state)
        Scenic.Scene.put_child(updated, :title_field, :focus)
        {:noreply, updated}

      was_open? and not open? ->
        rerender(scene, %{scene.assigns.state | open?: false, error: nil})

      true ->
        {:noreply, scene}
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    # Re-centre on resize. The draft is in this component's state, so it
    # survives the rebuild that the new geometry requires.
    state = %{scene.assigns.state | frame: frame}
    rerender(scene, state)
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── field events ──────────────────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event({:text_changed, :title_field, text}, _from, scene) do
    # Only the draft changes; nothing is re-rendered, so the field the user is
    # typing into is never touched.
    {:halt, put_draft(scene, :title, text)}
  end

  def handle_event({:text_changed, :description_field, text}, _from, scene) do
    {:halt, put_draft(scene, :description, text)}
  end

  def handle_event({:value_changed, :priority_select, priority}, _from, scene) do
    {:halt, put_draft(scene, :priority, priority)}
  end

  def handle_event({:value_changed, :status_select, status}, _from, scene) do
    {:halt, put_draft(scene, :status, status)}
  end

  def handle_event({:enter_pressed, :title_field, _text}, _from, scene) do
    {:halt, submit(scene)}
  end

  def handle_event({:escape_pressed, _id}, _from, scene) do
    ViewStore.close_dialog()
    {:halt, scene}
  end

  def handle_event({:click, :create_todo}, _from, scene), do: {:halt, submit(scene)}

  def handle_event({:click, :cancel_todo}, _from, scene) do
    ViewStore.close_dialog()
    {:halt, scene}
  end

  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}
  def handle_event(_event, _from, scene), do: {:halt, scene}

  # ── input ─────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # Clicking the dim outside the panel cancels, which is what every modal in
  # every application does. The panel itself swallows clicks so that a stray
  # click inside the dialog does not close it.
  def handle_input({:cursor_button, {:btn_left, 0, _mods, _coords}}, :dialog_scrim, scene) do
    ViewStore.close_dialog()
    {:noreply, scene}
  end

  def handle_input({:cursor_button, _button}, :dialog_panel, scene), do: {:noreply, scene}
  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # ── submit ────────────────────────────────────────────────────────────────

  defp submit(scene) do
    draft = scene.assigns.state.draft

    case Validate.new_todo_form(draft) do
      :ok ->
        TodoStore.create_todo(draft)
        ViewStore.show_status("Created \"#{String.trim(draft.title)}\"")
        ViewStore.close_dialog()
        scene

      {:error, message} ->
        {:noreply, updated} = rerender(scene, %{scene.assigns.state | error: message})
        updated
    end
  end

  defp put_draft(scene, key, value) do
    state = %{scene.assigns.state | draft: Map.put(scene.assigns.state.draft, key, value)}
    assign(scene, state: state)
  end

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  defp render(%{open?: false}), do: Graph.build()

  defp render(%{frame: frame, draft: draft, error: error}) do
    bounds = ModalShell.bounds(frame, @panel)
    pad = Theme.space(:lg)
    x = bounds.x + pad
    width = bounds.width - pad * 2
    control_h = Theme.height(:control)

    Graph.build()
    |> ModalShell.overlay(frame, :dialog_scrim, fill: Theme.color(:scrim))
    |> ModalShell.panel(bounds, :dialog_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text("New TODO",
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 40}
    )
    |> error_text(error, x, bounds.y + 64)
    |> label("Title", x, bounds.y + 92)
    |> TextField.add_to_graph(
      %{
        # TextField lays out from its frame's *size* and is positioned by the
        # parent's translate — passing a pinned frame alone draws it at the
        # component's origin.
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, control_h}}),
        id: :title_field,
        mode: :single_line,
        input_mode: :direct,
        initial_text: draft.title,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :title_field,
      translate: {x, bounds.y + 100}
    )
    |> label("Description", x, bounds.y + 160)
    |> TextField.add_to_graph(
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, 96}}),
        id: :description_field,
        input_mode: :direct,
        initial_text: draft.description,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :description_field,
      translate: {x, bounds.y + 168}
    )
    |> label("Priority", x, bounds.y + 288)
    |> LukesDropDown.add_to_graph({@priorities, draft.priority},
      id: :priority_select,
      width: 200,
      height: control_h,
      direction: :up,
      translate: {x, bounds.y + 296}
    )
    |> label("Status", x + 220, bounds.y + 288)
    |> LukesDropDown.add_to_graph({Status.options(), draft.status},
      id: :status_select,
      width: 200,
      height: control_h,
      direction: :up,
      translate: {x + 220, bounds.y + 296}
    )
    |> Scenic.Components.button("Cancel",
      id: :cancel_todo,
      width: 100,
      height: control_h,
      theme: Theme.widget_theme(),
      t: {bounds.x + bounds.width - 230, bounds.y + bounds.height - 56}
    )
    |> Scenic.Components.button("Create",
      id: :create_todo,
      width: 100,
      height: control_h,
      theme: Theme.widget_theme(:primary),
      t: {bounds.x + bounds.width - 120, bounds.y + bounds.height - 56}
    )
  end

  defp label(graph, text, x, y) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, y}
    )
  end

  defp error_text(graph, nil, _x, _y), do: graph

  defp error_text(graph, message, x, y) do
    Scenic.Primitives.text(graph, message,
      id: :dialog_error,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:error),
      translate: {x, y}
    )
  end
end
