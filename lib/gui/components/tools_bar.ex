defmodule TodoMe.GUI.Components.ToolsBar do
  @moduledoc """
  Search field, filter and sort dropdowns, view toggle and the New-TODO button.

  This is a process component rather than primitives drawn by the renderizer,
  for one reason: it owns three Scenic input widgets. A widget that has focus
  cannot be recreated without losing that focus mid-keystroke, so the thing
  holding it must survive scene re-renders — which means it must be a child
  with an identity, not a group the root rebuilds.

  It subscribes to the TODO snapshot itself so its labels track the query no
  matter who changed it (a keyboard binding, a host application, a spex),
  rather than being hydrated once at build time as the pass-1 tools row was
  (`DEEP_DIVE.md` D15). Snapshot changes update the live widgets through
  `put_child` and `Graph.modify`; the graph is rebuilt only when the frame
  changes.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.SpareParts.LukesDropDown
  alias ScenicWidgets.TextField
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @filters [
    {"Top priority", {:top_priority, 25}},
    {"All", :all},
    {"Active", :active},
    {"High priority", :high_priority},
    {"Next 30 days", :next_30_days},
    {"This week", :this_week},
    {"This month", :this_month},
    {"Overdue", :overdue},
    {"Needs triage", :needs_triage},
    {"Newest 20", {:newest, 20}},
    {"Oldest 20", {:oldest, 20}},
    {"Random 20", {:random, 20}},
    {"Done", :done},
    {"Cancelled", :cancelled}
  ]

  @sorts [
    {"Default", :default},
    {"Priority (high first)", :priority_high},
    {"Priority (low first)", :priority_low},
    {"Newest first", :date_newest},
    {"Oldest first", :date_oldest},
    {"Title A-Z", :title_asc},
    {"Title Z-A", :title_desc}
  ]

  @search_width 260
  @dropdown_width 220
  @button_width 120

  def filters, do: @filters
  def sorts, do: @sorts

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ToolsBar needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    view = Scenic.PubSub.get(Sources.view()) || %{mode: :list}

    state = %{frame: frame, todos: todos, view: view}
    graph = render(state)

    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # ── store snapshots ───────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    old = scene.assigns.state.todos
    state = %{scene.assigns.state | todos: todos}

    scene =
      scene
      |> assign(state: state)
      |> sync_dropdown(:filter_select, old.filter, todos.filter, @filters)
      |> sync_dropdown(:sort_select, old.sort, todos.sort, @sorts)
      |> sync_search(old.search, todos.search)

    {:noreply, scene}
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state.view
    state = %{scene.assigns.state | view: view}
    scene = assign(scene, state: state)

    if old.mode == view.mode do
      {:noreply, scene}
    else
      # Only the toggle's caption changed; modifying the label leaves every
      # widget in this bar — and any focus one of them holds — untouched.
      graph =
        Graph.modify(
          scene.assigns.graph,
          :view_toggle_label,
          &text_label(&1, toggle_label(view.mode))
        )

      {:noreply, scene |> assign(graph: graph) |> push_graph(graph)}
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # ── messages from the root scene ──────────────────────────────────────────

  # Rebuilding this component recreates every widget it owns — and kills any
  # that are still initialising, which is what a window resize at boot used to
  # do. Its controls are laid out from the left edge, so a width change only
  # affects the background: resize that in place and leave the widgets alone.
  # Only a height change (which a fixed-height bar never sees) needs a rebuild.
  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    old = scene.assigns.state.frame
    state = %{scene.assigns.state | frame: frame}

    cond do
      frame.size == old.size ->
        {:noreply, assign(scene, state: state)}

      frame.size.height == old.size.height ->
        graph =
          Graph.modify(scene.assigns.graph, :tools_background, fn primitive ->
            Scenic.Primitive.put(primitive, frame.size.box)
          end)

        {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}

      true ->
        graph = render(state)
        {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
    end
  end

  def handle_put(:focus_search, scene) do
    Scenic.Scene.put_child(scene, :search_field, :focus)
    {:noreply, scene}
  end

  def handle_put(:blur_search, scene) do
    Scenic.Scene.put_child(scene, :search_field, :blur)
    {:noreply, scene}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  # A dropdown casts this to its parent when it opens, so the parent can stop
  # treating the next click as a click on whatever is underneath the list.
  # Without this clause the cast reaches the default handler and the component
  # dies (`DEEP_DIVE.md` D4a).
  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── events from child widgets ─────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event({:value_changed, :filter_select, filter}, _from, scene) do
    TodoStore.set_filter(filter)
    {:halt, scene}
  end

  def handle_event({:value_changed, :sort_select, sort}, _from, scene) do
    TodoStore.set_sort(sort)
    {:halt, scene}
  end

  def handle_event({:text_changed, :search_field, text}, _from, scene) do
    TodoStore.set_search(text)
    {:halt, scene}
  end

  def handle_event({:escape_pressed, :search_field}, _from, scene) do
    ViewStore.set_focus(:list)
    Scenic.Scene.put_child(scene, :search_field, :blur)
    {:halt, scene}
  end

  def handle_event({:enter_pressed, :search_field, _text}, _from, scene) do
    ViewStore.set_focus(:list)
    Scenic.Scene.put_child(scene, :search_field, :blur)
    {:halt, scene}
  end

  def handle_event({:focus_gained, :search_field}, _from, scene) do
    ViewStore.set_focus(:search)
    {:halt, scene}
  end

  def handle_event({:click, :clear_search}, _from, scene) do
    TodoStore.set_search("")
    # The store owns the query; the field is a separate copy of it, so it has
    # to be told as well or the box keeps showing a search that is over.
    Scenic.Scene.put_child(scene, :search_field, "")
    {:halt, scene}
  end

  def handle_event({:click, :view_toggle}, _from, scene) do
    ViewStore.toggle_mode()
    {:halt, scene}
  end

  def handle_event({:click, :new_todo}, _from, scene) do
    ViewStore.open_dialog(:new_todo)
    {:halt, scene}
  end

  # Buttons in this fork emit :btn_pressed on press and :click on release.
  # Only :click is acted on; swallowing the press here keeps it from reaching
  # the root scene and firing the same action twice (`DEEP_DIVE.md` D5).
  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}
  def handle_event({:btn_released, _id}, _from, scene), do: {:halt, scene}
  def handle_event({:focus_lost, _id}, _from, scene), do: {:halt, scene}

  # Scenic's `:cont` is a three-element return — `{:cont, event, scene}`.
  # Returning `{:cont, scene}` is a GenServer stop, which took this component
  # (and the widgets it owns) down on the first unmatched widget event.
  def handle_event(event, _from, scene), do: {:cont, event, scene}

  # ── rendering ─────────────────────────────────────────────────────────────

  # Coordinates here are local to the component: the renderizer translates it
  # to its frame's pin, so this graph starts at {0, 0}.
  defp render(%{frame: frame, todos: todos, view: view}) do
    pad = Theme.space(:md)
    gap = Theme.space(:sm)
    height = Theme.height(:control)
    y = (frame.size.height - height) / 2
    clear_width = 32

    search_x = pad
    clear_x = search_x + @search_width + 2
    filter_x = clear_x + clear_width + gap * 2
    sort_x = filter_x + @dropdown_width + gap
    toggle_x = sort_x + @dropdown_width + gap * 2
    new_x = toggle_x + @button_width + gap

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, id: :tools_background, fill: Theme.color(:bar))
    |> TextField.add_to_graph(
      %{
        # Positioned by translate, not by the frame's pin: the widget lays out
        # from the frame's size only.
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {@search_width, height}}),
        id: :search_field,
        mode: :single_line,
        input_mode: :direct,
        initial_text: todos.search,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :search_field,
      translate: {search_x, y}
    )
    |> Scenic.Components.button("x",
      id: :clear_search,
      width: clear_width,
      height: height,
      theme: Theme.widget_theme(),
      t: {clear_x, y}
    )
    |> LukesDropDown.add_to_graph({@filters, todos.filter},
      id: :filter_select,
      width: @dropdown_width,
      height: height,
      translate: {filter_x, y}
    )
    |> LukesDropDown.add_to_graph({@sorts, todos.sort},
      id: :sort_select,
      width: @dropdown_width,
      height: height,
      translate: {sort_x, y}
    )
    |> toggle_button(toggle_x, y, height, view)
    |> Scenic.Components.button("New TODO",
      id: :new_todo,
      width: @button_width + 20,
      height: height,
      theme: Theme.widget_theme(),
      t: {new_x, y}
    )
  end

  # The toggle's caption lives in its own text primitive so a mode change can
  # be a Graph.modify rather than a rebuild of the button.
  defp toggle_button(graph, x, y, height, view) do
    graph
    |> Scenic.Primitives.group(
      fn g ->
        g
        |> Scenic.Primitives.rrect({@button_width, height, Theme.radius()},
          id: :view_toggle,
          fill: Theme.color(:surface_raised),
          stroke: {1, Theme.color(:border)},
          input: [:cursor_button]
        )
        |> Scenic.Primitives.text(toggle_label(view.mode),
          id: :view_toggle_label,
          font: Theme.font_name(),
          font_size: Theme.font_size(:label),
          fill: Theme.color(:text),
          text_align: :center,
          translate: {@button_width / 2, height / 2 + 5}
        )
      end,
      translate: {x, y}
    )
  end

  defp toggle_label(:list), do: "Kanban"
  defp toggle_label(:kanban), do: "List"

  defp text_label(primitive, label), do: Scenic.Primitive.put(primitive, label)

  # Positional input on the toggle: the primitive carries `input:`, so the
  # component must NOT also request :cursor_button, or every click arrives
  # twice (todo_app's moduledoc documents this trap).
  @impl Scenic.Scene
  def handle_input({:cursor_button, {:btn_left, 0, _mods, _coords}}, :view_toggle, scene) do
    ViewStore.toggle_mode()
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp sync_dropdown(scene, _id, same, same, _items), do: scene

  defp sync_dropdown(scene, id, _old, new_value, items) do
    # LukesDropDown takes the selected item id through handle_put, so the
    # widget updates in place instead of being rebuilt with a new initial.
    # Only values the dropdown actually offers are sent: a query set from
    # somewhere else (a host, a test) can legitimately be something no menu
    # entry names, and the widget rejects it with a warning.
    if Enum.any?(items, fn {_label, value} -> value == new_value end) do
      Scenic.Scene.put_child(scene, id, new_value)
    end

    scene
  end

  defp sync_search(scene, same, same), do: scene

  defp sync_search(scene, _old, new_text) do
    Scenic.Scene.put_child(scene, :search_field, new_text)
    scene
  end
end
