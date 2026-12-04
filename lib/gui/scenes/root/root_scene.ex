defmodule TodoMe.GUI.RootScene do
  @moduledoc """
  The standalone window's root scene.

  It does three things and delegates everything else:

  1. Holds the frame and the view snapshot, and asks the renderizer to bring
     the layer stack in line with them.
  2. Translates keyboard input into store actions through
     `TodoMe.GUI.Keymap`, so the backend never learns which key was pressed.
  3. Enforces focus, because Scenic focus lives in components: the store says
     *what* should have the keyboard and this scene tells that component.

  It holds no domain state. Panes, bars and dialogs subscribe to the stores
  directly, so a new TODO or a changed filter never travels through here.
  """

  use Scenic.Scene
  require Logger

  alias TodoMe.GUI.Components.TodoListPane
  alias TodoMe.GUI.Keymap
  alias TodoMe.GUI.RootScene.Renderizer
  alias TodoMe.GUI.Widgets.Dropdown
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @initial_view %{
    mode: :list,
    selected_uuid: nil,
    editing?: false,
    focus: :list,
    dialog: nil,
    status_message: nil
  }

  # Standalone, this is the viewport's root and fills it. Hosted (through
  # `TodoMe.GUI.Components.Workspace`), the host passes the frame to fill and
  # owns the window: no reshape events, and no registered name, since the host
  # may draw a new workspace before the old one has stopped.
  @impl Scenic.Scene
  def init(%Scenic.Scene{} = scene, args, _opts) do
    hosted? = match?(%{frame: %Widgex.Frame{}}, args)

    state = %{
      frame: if(hosted?, do: args.frame, else: Widgex.Frame.new(scene.viewport)),
      hosted?: hosted?,
      # A host takes the keyboard away while something of its own needs it
      # (a dialog over the workspace): `keys?: false` in the data it passes.
      keys?: not hosted? or Map.get(args, :keys?, true),
      view: Scenic.PubSub.get(Sources.view()) || @initial_view,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    }

    # The saved theme mode (T-53) is in force before anything is drawn; a
    # switch while running redraws everything (`render_snapshot/2`).
    TodoMe.GUI.Theme.put_mode(Map.get(state.view, :theme, :night))

    graph = Renderizer.render(Scenic.Graph.build(), scene, nil, state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    TodoStore.cursor_view(state.view.mode)

    unless hosted?, do: Process.register(self(), __MODULE__)

    # Subscribe only after the first push. The retained snapshots then arrive
    # as ordinary updates rather than racing init, and nothing published in
    # between can be missed. Both sources are needed: the view decides the
    # layer stack, and the keymap needs the cursor, which lives with the
    # TODOs.
    Scenic.PubSub.subscribe(Sources.view())
    Scenic.PubSub.subscribe(Sources.todos())

    # :viewport for reshape, :key for the keymap. Positional input belongs to
    # the components that own the primitives — requesting :cursor_button here
    # as well would deliver every click twice. A hosted workspace is resized
    # by its host (`handle_update/3`), not by the viewport.
    cond do
      not hosted? -> request_input(scene, [:viewport, :key])
      state.keys? -> request_input(scene, [:key])
      true -> :ok
    end

    {:ok, scene}
  end

  # ── store snapshots ───────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state.view
    pin_open_todo(old, view)
    name_cursor_view(old, view)
    scene = render_snapshot(scene, %{scene.assigns.state | view: view})
    {:noreply, apply_focus(scene, old, view)}
  end

  # The TODO snapshot changes no layer — panes and bars subscribe themselves —
  # so it is kept only for the keymap context.
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    {:noreply, assign(scene, state: %{scene.assigns.state | todos: todos})}
  end

  def handle_info({:end_pick_hold, ref}, scene),
    do: {:noreply, Dropdown.end_pick_hold(scene, ref)}

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # The open TODO and the cursor are one "current" TODO, so the collection
  # store is told what the pane shows and keeps the cursor on it when a query
  # hides it (QA Q-027).
  defp pin_open_todo(%{selected_uuid: same}, %{selected_uuid: same}), do: :ok
  defp pin_open_todo(_old, view), do: TodoStore.pin(view.selected_uuid)

  # The board draws every TODO, the list only what the query keeps, so the
  # collection store is told which one the cursor walks (QA B-238).
  defp name_cursor_view(%{mode: same}, %{mode: same}), do: :ok
  defp name_cursor_view(_old, view), do: TodoStore.cursor_view(view.mode)

  # ── input ─────────────────────────────────────────────────────────────────

  # A host re-adding the workspace with a new frame (its window resized, or
  # its layout moved): the same redraw as a standalone reshape.
  @impl Scenic.Scene
  def handle_update(%{frame: %Widgex.Frame{} = frame} = data, _opts, scene) do
    keys? = Map.get(data, :keys?, true)
    scene = hand_keys(scene, scene.assigns.state.keys?, keys?)
    {:noreply, render_snapshot(scene, %{scene.assigns.state | frame: frame, keys?: keys?})}
  end

  defp hand_keys(scene, same, same), do: scene

  # The details pane asks for keys itself while editing, so it is told too:
  # a layer-set render would not reach it (Merlinex M-142, F-095). So does
  # the New TODO dialog while open (Merlinex M-384, F-301), and the tools
  # bar, whose search box the host's menu press blurred (Merlinex M-404),
  # and the confirm prompts, which ask for keys while open (Merlinex M-551).
  defp hand_keys(scene, _was, true) do
    :ok = request_input(scene, [:key])
    Scenic.Scene.put_child(scene, :details_pane, {:host_keys, true})
    Scenic.Scene.put_child(scene, :new_todo_dialog, {:host_keys, true})
    Scenic.Scene.put_child(scene, :tools_bar, {:host_keys, true})
    Scenic.Scene.put_child(scene, :confirm_delete, {:host_keys, true})
    Scenic.Scene.put_child(scene, :confirm_complete, {:host_keys, true})
    Scenic.Scene.put_child(scene, :confirm_quit, {:host_keys, true})
    scene
  end

  defp hand_keys(scene, _was, false) do
    :ok = unrequest_input(scene, [:key])
    Scenic.Scene.put_child(scene, :details_pane, {:host_keys, false})
    Scenic.Scene.put_child(scene, :new_todo_dialog, {:host_keys, false})
    Scenic.Scene.put_child(scene, :tools_bar, {:host_keys, false})
    Scenic.Scene.put_child(scene, :confirm_delete, {:host_keys, false})
    Scenic.Scene.put_child(scene, :confirm_complete, {:host_keys, false})
    Scenic.Scene.put_child(scene, :confirm_quit, {:host_keys, false})
    scene
  end

  @impl Scenic.Scene
  def handle_input({:viewport, {:reshape, {width, height}}}, _context, scene) do
    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, height}})
    {:noreply, render_snapshot(scene, %{scene.assigns.state | frame: frame})}
  end

  # A key already on its way when the host took the keyboard away.
  def handle_input({:key, _key_input}, _context, %{assigns: %{state: %{keys?: false}}} = scene),
    do: {:noreply, scene}

  def handle_input({:key, key_input}, _context, scene) do
    state = scene.assigns.state

    key_input
    |> Keymap.translate(key_context(state))
    |> Enum.each(&run_action(scene, &1))

    {:noreply, scene}
  end

  # Just after Day / Night was picked every press arrives captured: the
  # double-click's tail on the closed menu goes nowhere, any other press is
  # sent on (`Dropdown.held_press/2`, the hold `handle_event/3` takes below).
  def handle_input({:cursor_button, press}, _context, %{assigns: %{pick_hold: {_, _}}} = scene),
    do: {:noreply, Dropdown.held_press(scene, press)}

  # A press on bare chrome opens nothing, but blurred the field being typed
  # in, and nothing else heard it to give the keyboard back (QA B-185).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :background, scene) do
    ViewStore.keep_typing()
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # Page Up/Down in the list moves as many rows as it draws: a fixed ten
  # skipped rows in a short window (QA B-395). The board keeps the default.
  defp key_context(%{view: %{mode: :list}} = state) do
    page_rows = TodoListPane.page_rows(Renderizer.frames(state).main)
    Keymap.context(state.view, state.todos, page_rows)
  end

  defp key_context(state), do: Keymap.context(state.view, state.todos)

  # An action is either a call on a store or a message to a component; the
  # keymap decides which, and neither knows what key produced it.
  defp run_action(_scene, {module, function, args}) when is_atom(function) do
    apply(module, function, args)
  end

  defp run_action(scene, {:put_child, id, message}) do
    Scenic.Scene.put_child(scene, id, message)
  end

  # ── a host's view switch ──────────────────────────────────────────────────

  # A host that takes the workspace off screen stops it, and with it what the
  # panes hold that the stores don't: the details editor's unsaved draft came
  # back as the stored TODO while the store still said unsaved (Merlinex
  # M-144). The host asks for the theme switch's carry first and hands it to
  # the workspace it adds again (Workspace's contract).
  @impl GenServer
  def handle_call(:carry_out, _from, scene), do: {:reply, carry_out(scene), scene}

  @impl Scenic.Scene
  def handle_put({:carry_in, carried}, scene) when is_map(carried),
    do: {:noreply, carry_in(scene, carried)}

  # A host's Edit menu (Merlinex's Undo, Redo, Cut, Copy, Paste) acts in the
  # field that had the keyboard when the menu opened, as the chord would
  # (Merlinex M-474, F-380). The New TODO dialog is the one with such fields
  # so far; closed, it does nothing.
  def handle_put({:field_action, action}, scene) when action in [:undo, :redo, :cut, :copy, :paste] do
    Scenic.Scene.put_child(scene, :new_todo_dialog, {:field_action, action})
    {:noreply, scene}
  end

  # ── events ────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}

  # A menubar menu takes no pointer capture, so the pane must ignore the
  # focus its rows' presses give the field underneath (QA B-152).
  def handle_event({:menu_opened}, _from, scene) do
    Scenic.Scene.put_child(scene, :details_pane, :menu_opened)
    {:halt, scene}
  end

  # Opening a menubar menu or a toolbar list is a click outside the editor's
  # field, so the field blurred itself while focus stayed `:details`, and
  # nothing refocused it when the menu closed: typing was lost (QA B-099,
  # B-100). A row that opens a dialog moves focus to `:dialog` after this,
  # which blurs the editor again.
  #
  # `how` is `:give_back` when the one menu closed with nothing sent
  # elsewhere: the pane's field it took the keyboard from gets it back
  # (T-181).
  def handle_event({:menu_closed}, from, scene),
    do: handle_event({:menu_closed, :closed}, from, scene)

  def handle_event({:menu_closed, how}, _from, scene) do
    Scenic.Scene.put_child(scene, :details_pane, {:menu_closed, how})

    case scene.assigns.state.view do
      %{focus: :details, editing?: true, dialog: nil} -> focus(scene, :details)
      _other -> :ok
    end

    {:halt, scene}
  end

  # Day / Night was picked (T-53). The switch rebuilds every layer, which
  # stops the tools bar and the hold it took on the closed menu (QA B-224),
  # so this scene, which outlives the rebuild, holds the same area (global
  # coordinates) for the same double-click window.
  def handle_event({:hold_after_theme_pick, area}, _from, scene),
    do: {:halt, Dropdown.hold_after_menu_pick(scene, area)}

  # A text field whose copy, cut or paste the clipboard refused (no
  # wl-clipboard, xclip or xsel, or a tool that timed out). Every host passes
  # it up; swallowed, Ctrl+V did nothing and said nothing (QA B-119).
  def handle_event({:clipboard_error, op, reason}, _from, scene) do
    ViewStore.show_status(clipboard_error_text(op, reason), :error)
    {:halt, scene}
  end

  def handle_event(event, _from, scene) do
    # No silent catch-all: an event that reaches the root unhandled means a
    # child was renamed or a widget changed its vocabulary, and pass 1 lost
    # working features to exactly that silence (DEEP_DIVE D17).
    Logger.debug("RootScene ignored event: #{inspect(event)}")
    {:halt, scene}
  end

  defp clipboard_error_text(op, {:executable_not_found, names}) when is_list(names),
    do: "Couldn't #{op}: no clipboard tool found (install wl-clipboard, xclip or xsel)"

  defp clipboard_error_text(op, {:executable_not_found, name}),
    do: "Couldn't #{op}: #{name} not found"

  defp clipboard_error_text(op, :timeout), do: "Couldn't #{op}: the clipboard didn't answer"

  defp clipboard_error_text(op, {status, _output}) when is_integer(status),
    do: "Couldn't #{op}: the clipboard tool failed (exit #{status})"

  defp clipboard_error_text(op, reason), do: "Couldn't #{op}: #{inspect(reason)}"

  # ── focus ─────────────────────────────────────────────────────────────────

  # Opening the editor is a focus change even when focus is already
  # `:details`: after a Save or Cancel it stays there, and without this the
  # second `e` left the title without the keyboard (QA B-030).
  defp apply_focus(scene, %{focus: :details, editing?: false}, %{focus: :details, editing?: true}) do
    focus(scene, :details)
    scene
  end

  defp apply_focus(scene, %{focus: focus}, %{focus: focus}), do: scene

  defp apply_focus(scene, old, new) do
    blur(scene, old.focus)
    focus(scene, new.focus)
    scene
  end

  defp focus(scene, :search), do: Scenic.Scene.put_child(scene, :tools_bar, :focus_search)
  defp focus(scene, :details), do: Scenic.Scene.put_child(scene, :details_pane, :focus)
  defp focus(_scene, _other), do: :ok

  defp blur(scene, :search), do: Scenic.Scene.put_child(scene, :tools_bar, :blur_search)
  defp blur(scene, :details), do: Scenic.Scene.put_child(scene, :details_pane, :blur)
  defp blur(scene, :subtask), do: Scenic.Scene.put_child(scene, :details_pane, :blur_subtask)

  defp blur(scene, :parent_pick),
    do: Scenic.Scene.put_child(scene, :details_pane, :blur_parent_pick)

  defp blur(scene, :blocker_pick),
    do: Scenic.Scene.put_child(scene, :details_pane, :blur_blocker_pick)

  defp blur(_scene, _other), do: :ok

  defp render_snapshot(scene, new_state) do
    {scene, old_state, carried} = switch_theme(scene, scene.assigns.state, new_state)
    graph = Renderizer.render(scene.assigns.graph, scene, old_state, new_state)

    scene
    |> assign(state: new_state, graph: graph)
    |> push_graph(graph)
    |> carry_in(carried)
  end

  # A new theme mode (T-53) is put in force, then every layer is stopped and
  # built again from nothing, so each child draws from the new tokens. A
  # switch changes colour only (shell spec §4, T-177): what a child holds
  # that the stores don't is asked for first and handed to its successor.
  defp switch_theme(scene, old_state, new_state) do
    mode = Map.get(new_state.view, :theme, :night)

    if Map.get(old_state.view, :theme, :night) == mode do
      {scene, old_state, %{}}
    else
      carried = carry_out(scene)
      TodoMe.GUI.Theme.put_mode(mode)
      cleared = Renderizer.clear(scene.assigns.graph)
      {scene |> assign(graph: cleared) |> push_graph(cleared), nil, carried}
    end
  end

  # The children whose own state outlives a theme switch. Each answers
  # `:theme_carry` with a term (or nil) and takes it back as a
  # `{:theme_carry, term}` put. A child that is slow or gone carries nothing:
  # the switch must never wait on it for long. `:main_pane` is whichever of
  # the list (its scroll), the board (each column's scroll) or the calendar
  # (its month and picked day) is showing; each answers. A child added here
  # needs a `:theme_carry` clause first: an unknown call stops a scene.
  @carried [:new_todo_dialog, :details_pane, :main_pane]
  @carry_timeout 500

  defp carry_out(scene) do
    for id <- @carried,
        {:ok, [pid | _]} <- [Scenic.Scene.child(scene, id)],
        carry = ask_carry(pid),
        carry != nil,
        into: %{},
        do: {id, carry}
  end

  defp ask_carry(pid) do
    GenServer.call(pid, :theme_carry, @carry_timeout)
  catch
    # Said, so a lost draft shows in the log rather than going silently.
    :exit, reason ->
      Logger.warning("theme switch: a child carried nothing over: #{inspect(reason)}")
      nil
  end

  defp carry_in(scene, carried) do
    Enum.each(carried, fn {id, carry} ->
      Scenic.Scene.put_child(scene, id, {:theme_carry, carry})
    end)

    scene
  end

  @doc false
  # Used by the keymap's Escape handling, which needs to know whether a text
  # widget swallowed the key before the scene saw it.
  def view_store, do: ViewStore
end
