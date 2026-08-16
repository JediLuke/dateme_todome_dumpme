defmodule TodoMe.GUI.Components.TodoDetailsPane do
  @moduledoc """
  The open TODO: its metadata, its body, its history, and the editor.

  Two rules shape this component.

  **Metadata saves immediately.** Status, priority and dates each go straight
  to the store when changed — merlinex's spec is explicit that metadata has no
  Save button, and it is right: choosing "blocked" from a dropdown is a
  decision, not a draft.

  **The editor's draft is local and survives snapshots.** Title and
  description are edited together and saved together, so they are held here
  until Save. While editing, incoming TODO snapshots are *not* allowed to
  re-render this pane: the pane would rebuild the text fields under the
  cursor, which in pass 1 restarted them per keystroke and inserted text
  backwards (`DEEP_DIVE.md` D4c).

  It also implements `handle_cast({:focus, id})`, because `LukesDropDown`
  casts that to its parent when it opens and a component without the clause
  dies on the first click of the status dropdown (D4a).
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.{DatePicker, TextField}
  alias ScenicWidgets.SpareParts.LukesDropDown
  alias TodoMe.Core.{Dates, History, Query, Status}
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.{RoundedTile, TagsRow}
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @priorities [
    {"No priority", nil},
    {"P1", 1},
    {"P2", 2},
    {"P3", 3},
    {"P5", 5},
    {"P8", 8},
    {"P13", 13},
    {"P21", 21}
  ]

  @history_shown 4

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "TodoDetailsPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    view = Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil, editing?: false}

    state = %{frame: frame, todos: todos, view: view, draft: nil}
    state = sync_draft(state)
    graph = render(state)

    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # ── snapshots ─────────────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    state = %{scene.assigns.state | todos: todos}

    # An external change while the user is typing must not rebuild the fields
    # they are typing into. The draft wins until it is saved or cancelled.
    if state.view.editing? do
      {:noreply, assign(scene, state: state)}
    else
      {:noreply, rerender(scene, sync_draft(state))}
    end
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state.view
    state = %{scene.assigns.state | view: view}

    changed_todo? = view.selected_uuid != old.selected_uuid
    entered_edit? = view.editing? and not old.editing?
    left_edit? = old.editing? and not view.editing?

    if changed_todo? or entered_edit? or left_edit? do
      {:noreply, rerender(scene, sync_draft(state))}
    else
      {:noreply, assign(scene, state: state)}
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # ── messages ──────────────────────────────────────────────────────────────

  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size,
      do: {:noreply, assign(scene, state: state)},
      else: {:noreply, rerender(scene, state)}
  end

  def handle_put(:focus, scene) do
    if scene.assigns.state.view.editing? do
      Scenic.Scene.put_child(scene, :title_editor, :focus)
    end

    {:noreply, scene}
  end

  def handle_put(:blur, scene) do
    Scenic.Scene.put_child(scene, :title_editor, :blur)
    Scenic.Scene.put_child(scene, :description_editor, :blur)
    {:noreply, scene}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── immediate-save metadata ───────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event({:value_changed, :status_select, status}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_status(todo.uuid, status) end)
  end

  def handle_event({:value_changed, :priority_select, priority}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_priority(todo.uuid, priority) end)
  end

  def handle_event({:date_selected, :due_date, date}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_due_date(todo.uuid, date) end)
  end

  def handle_event({:date_cleared, :due_date}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_due_date(todo.uuid, nil) end)
  end

  def handle_event({:date_selected, :planned_date, date}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_planned_date(todo.uuid, date) end)
  end

  def handle_event({:date_cleared, :planned_date}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.set_planned_date(todo.uuid, nil) end)
  end

  # ── the editor ────────────────────────────────────────────────────────────

  # ScenicWidgets.TextField reports {:text_changed, id, text}; Scenic's own
  # text_field reports {:value_changed, ...}. Pass 1 mixed the two and dropped
  # every title edit (D4b), so both are matched and only this widget is used.
  def handle_event({:text_changed, :title_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :title, text)}

  def handle_event({:value_changed, :title_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :title, text)}

  def handle_event({:text_changed, :description_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :description, text)}

  def handle_event({:value_changed, :description_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :description, text)}

  def handle_event({:save_requested, _id, _text}, _from, scene), do: {:halt, save(scene)}
  def handle_event({:click, :save_todo}, _from, scene), do: {:halt, save(scene)}

  def handle_event({:escape_pressed, _id}, _from, scene) do
    ViewStore.set_editing(false)
    {:halt, scene}
  end

  def handle_event({:click, :cancel_edit}, _from, scene) do
    ViewStore.set_editing(false)
    {:halt, scene}
  end

  def handle_event({:click, :edit_todo}, _from, scene) do
    ViewStore.set_editing(true)
    {:halt, scene}
  end

  def handle_event({:click, :complete_todo}, _from, scene) do
    with_todo(scene, fn todo -> TodoStore.toggle_complete(todo.uuid) end)
  end

  def handle_event({:click, :delete_todo}, _from, scene) do
    ViewStore.open_dialog(:confirm_delete)
    {:halt, scene}
  end

  def handle_event({:click, :close_details}, _from, scene) do
    ViewStore.close_details()
    {:halt, scene}
  end

  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}
  def handle_event(_event, _from, scene), do: {:halt, scene}

  defp save(scene) do
    state = scene.assigns.state

    case {current_todo(state), state.draft} do
      {%Memelex.TidBit{} = todo, %{} = draft} ->
        TodoStore.update_todo(todo.uuid, %{
          title: draft.title,
          description: draft.description
        })

        ViewStore.set_editing(false)

      _nothing_open ->
        :ok
    end

    scene
  end

  defp with_todo(scene, fun) do
    case current_todo(scene.assigns.state) do
      %Memelex.TidBit{} = todo -> fun.(todo)
      nil -> :ok
    end

    {:halt, scene}
  end

  defp put_draft(scene, key, value) do
    draft = Map.put(scene.assigns.state.draft || %{title: "", description: ""}, key, value)
    assign(scene, state: %{scene.assigns.state | draft: draft})
  end

  defp sync_draft(state) do
    case current_todo(state) do
      nil -> %{state | draft: nil}
      todo -> %{state | draft: %{title: todo.title || "", description: todo.data || ""}}
    end
  end

  defp current_todo(%{todos: todos, view: %{selected_uuid: uuid}}) when is_binary(uuid) do
    Enum.find(todos.all, &(&1.uuid == uuid))
  end

  defp current_todo(_state), do: nil

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  defp render(%{frame: %{size: %{width: width}}}) when width <= 0, do: Graph.build()

  defp render(state) do
    case current_todo(state) do
      nil -> closed_or_missing(state)
      todo -> if state.view.editing?, do: editor(state, todo), else: viewer(state, todo)
    end
  end

  # The pane is a permanent layer, so with nothing selected it draws nothing at
  # all and the list shows through at full width. Only a TODO that was open and
  # then vanished gets the explanation.
  defp closed_or_missing(%{view: %{selected_uuid: nil}}), do: Graph.build()
  defp closed_or_missing(%{frame: frame}), do: missing(frame)

  # A TODO can vanish underneath an open details pane — deleted here, or by
  # another memex client. Saying so beats rendering an empty shell.
  defp missing(frame) do
    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
    |> Scenic.Primitives.text("This TODO is no longer here",
      font: Theme.font_name(),
      font_size: Theme.font_size(:body),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3}
    )
  end

  defp viewer(%{frame: frame}, todo) do
    pad = Theme.space(:lg)
    width = frame.size.width - pad * 2
    control_h = Theme.height(:control)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
    |> Scenic.Primitives.text(todo.title || "Untitled",
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {pad, 40}
    )
    |> TagsRow.draw(%{tags: todo.tags, at: {pad, 54}, max_width: width})
    |> tiles(todo, pad, 84, width)
    |> Scenic.Primitives.text("Status",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, 156}
    )
    |> LukesDropDown.add_to_graph({Status.options(), todo.status},
      id: :status_select,
      width: 170,
      height: control_h,
      translate: {pad, 164}
    )
    |> Scenic.Primitives.text("Priority",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad + 190, 156}
    )
    |> LukesDropDown.add_to_graph({@priorities, Query.int_priority(todo)},
      id: :priority_select,
      width: 150,
      height: control_h,
      translate: {pad + 190, 164}
    )
    |> DatePicker.add_to_graph(
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {170, control_h}}),
        id: :due_date,
        selected: Dates.due_date(todo) |> Dates.to_date(),
        placeholder: "Due date"
      },
      translate: {pad, 212}
    )
    |> DatePicker.add_to_graph(
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {170, control_h}}),
        id: :planned_date,
        selected: Dates.planned_date(todo) |> Dates.to_date(),
        placeholder: "Planned"
      },
      translate: {pad + 190, 212}
    )
    |> body(todo, pad, 264, width, frame)
    |> timeline(todo, pad, frame)
    |> actions(todo, frame, pad)
  end

  defp tiles(graph, todo, x, y, width) do
    tile_width = (width - Theme.space(:sm) * 2) / 3

    [
      {"Created", stamp(todo.created)},
      {"Modified", stamp(todo.modified)},
      {"Due", Dates.due_date(todo) |> Dates.to_date() |> stamp()}
    ]
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {{label, value}, index}, acc ->
      RoundedTile.draw(acc, %{
        frame:
          Widgex.Frame.new(%{
            pin: {x + index * (tile_width + Theme.space(:sm)), y},
            size: {tile_width, 56}
          }),
        line1: label,
        line2: value,
        margin: 0,
        radius: Theme.radius(),
        font_size: Theme.font_size(:small),
        fill_color: Theme.color(:surface_raised),
        text_color: Theme.color(:text)
      })
    end)
  end

  defp stamp(nil), do: "—"

  defp stamp(value) do
    case Dates.to_date(value) do
      %Date{} = date -> Date.to_iso8601(date)
      _unparseable -> "—"
    end
  end

  defp body(graph, todo, x, y, width, frame) do
    available = max(frame.size.height - y - 190, 40)

    graph
    |> Scenic.Primitives.text("Description",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, y}
    )
    |> Scenic.Primitives.rect({width, available},
      fill: Theme.color(:chrome),
      translate: {x, y + 8}
    )
    |> wrapped_text(
      todo.data || "(no description)",
      x + Theme.space(:sm),
      y + 28,
      width,
      available
    )
  end

  # A plain reader, not an editor: the body is wrapped to the pane width and
  # clipped to the space available, and editing happens in the editor view.
  defp wrapped_text(graph, text, x, y, width, height) do
    chars_per_line = max(trunc(width / (Theme.font_size(:body) * 0.6)), 10)
    max_lines = max(trunc((height - 20) / 20), 1)

    text
    |> String.split("\n")
    |> Enum.flat_map(&wrap_line(&1, chars_per_line))
    |> Enum.take(max_lines)
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {line, index}, acc ->
      Scenic.Primitives.text(acc, line,
        font: Theme.font_name(),
        font_size: Theme.font_size(:body),
        fill: Theme.color(:text),
        translate: {x, y + index * 20}
      )
    end)
  end

  defp wrap_line("", _width), do: [""]

  defp wrap_line(line, width) do
    line
    |> String.split(" ")
    |> Enum.reduce([""], fn word, [current | rest] ->
      cond do
        current == "" ->
          [word | rest]

        String.length(current) + String.length(word) + 1 <= width ->
          [current <> " " <> word | rest]

        true ->
          [word, current | rest]
      end
    end)
    |> Enum.reverse()
  end

  defp timeline(graph, todo, x, frame) do
    {entries, remaining} = History.recent(todo, @history_shown)
    y = frame.size.height - 150

    graph =
      Scenic.Primitives.text(graph, "History",
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text_muted),
        translate: {x, y}
      )

    graph = timeline_entries(graph, entries, x, y + 18)

    cond do
      entries == [] ->
        Scenic.Primitives.text(graph, "nothing recorded yet",
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x, y + 18}
        )

      remaining > 0 ->
        Scenic.Primitives.text(graph, "+ #{remaining} earlier",
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x, y + 18 + length(entries) * 16}
        )

      true ->
        graph
    end
  end

  defp timeline_entries(graph, entries, x, y) do
    entries
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {entry, index}, acc ->
      label = [History.stamp(entry), entry.text] |> Enum.reject(&is_nil/1) |> Enum.join("  ")

      Scenic.Primitives.text(acc, String.slice(label, 0, 60),
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text),
        translate: {x, y + index * 16}
      )
    end)
  end

  defp actions(graph, todo, frame, pad) do
    y = frame.size.height - Theme.height(:control) - Theme.space(:md)
    control_h = Theme.height(:control)
    done? = todo.status == "done"

    graph
    |> Scenic.Components.button(if(done?, do: "Reopen", else: "Complete"),
      id: :complete_todo,
      width: 110,
      height: control_h,
      theme: Theme.widget_theme(),
      t: {pad, y}
    )
    |> Scenic.Components.button("Edit",
      id: :edit_todo,
      width: 90,
      height: control_h,
      theme: Theme.widget_theme(),
      t: {pad + 120, y}
    )
    |> Scenic.Components.button("Delete",
      id: :delete_todo,
      width: 90,
      height: control_h,
      theme: Theme.widget_theme(:danger),
      t: {pad + 220, y}
    )
    |> Scenic.Components.button("Close",
      id: :close_details,
      width: 90,
      height: control_h,
      theme: Theme.widget_theme(),
      t: {frame.size.width - 90 - pad, y}
    )
  end

  defp editor(%{frame: frame, draft: draft}, _todo) do
    pad = Theme.space(:lg)
    width = frame.size.width - pad * 2
    control_h = Theme.height(:control)
    body_height = max(frame.size.height - 240, 80)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
    |> Scenic.Primitives.text("Editing",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:accent),
      translate: {pad, 32}
    )
    |> TextField.add_to_graph(
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, control_h}}),
        id: :title_editor,
        mode: :single_line,
        input_mode: :direct,
        initial_text: draft.title,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :title_editor,
      translate: {pad, 44}
    )
    |> TextField.add_to_graph(
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, body_height}}),
        id: :description_editor,
        input_mode: :direct,
        initial_text: draft.description,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :description_editor,
      translate: {pad, 96}
    )
    |> Scenic.Primitives.text("ctrl+s saves, esc cancels",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, frame.size.height - 58}
    )
    |> Scenic.Components.button("Cancel",
      id: :cancel_edit,
      width: 90,
      height: control_h,
      theme: Theme.widget_theme(),
      t: {frame.size.width - 200 - pad, frame.size.height - control_h - Theme.space(:md)}
    )
    |> Scenic.Components.button("Save",
      id: :save_todo,
      width: 90,
      height: control_h,
      theme: Theme.widget_theme(:primary),
      t: {frame.size.width - 100 - pad, frame.size.height - control_h - Theme.space(:md)}
    )
  end
end
