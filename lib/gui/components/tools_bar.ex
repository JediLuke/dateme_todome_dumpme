defmodule TodoMe.GUI.Components.ToolsBar do
  @moduledoc """
  Search field, filter, sort and view dropdowns, the New-TODO button and the
  menubar.

  ## The menubar

  `ScenicWidgets.IconMenu`, the same widget quillex's top bar uses: a row of
  icon buttons, each opening a dropdown of rows built from
  `TodoMe.GUI.Commands` (so a menu row and its keyboard shortcut can never
  disagree) plus the settings that have no key — the time zone, and saving
  the settings as the defaults.

  The widget requests `:cursor_button` non-positionally and hit-tests its own
  dropdown, so a click on a row over the list would ALSO reach the card
  underneath it. The widget tells its parent where the open dropdown is
  (`{:dropdown_opened, id, bounds}`), and this bar answers by sizing an
  invisible `input:` rectangle over exactly that area: Scenic delivers a
  positional press to the topmost input-bearing primitive, so the shield
  takes it and ignores it, the widget still hears it, and the card never
  does. Bounded rather than a flag, so a missed close can only ever deaden
  the dropdown's own area.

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
  use TodoMe.GUI.CoalescedRender

  alias Scenic.Graph
  alias ScenicWidgets.TextField
  alias ScenicWidgets.IconMenu
  alias ScenicWidgets.Menu.Model.{Section, Toggle}
  alias TodoMe.Core.{Clock, Subtasks, Tags, Validate}
  alias TodoMe.GUI.{Commands, Keymap, NamedComponent, Theme}
  alias TodoMe.GUI.Components.{MainMenu, NewTodoDialog}
  alias TodoMe.GUI.Widgets.{Button, Dropdown, FieldText}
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
    {"Due date (soonest)", :due_soonest},
    {"Newest first", :date_newest},
    {"Oldest first", :date_oldest},
    {"Title A-Z", :title_asc},
    {"Title Z-A", :title_desc}
  ]

  # The view switch (shell spec §2 item 1, DESIGN.md "Segmented control"):
  # every view is one press away and the lit segment names the one you are
  # in. It took the View dropdown's slot (T-95 part 1b-1).
  @views [
    {"List", :list},
    {"Board", :kanban},
    {"Calendar", :calendar}
  ]

  @segment_modes Map.new(@views, fn {_label, mode} -> {:"view_seg_#{mode}", mode} end)
  @segment_ids Map.keys(@segment_modes)

  @dropdowns [:filter_select, :sort_select]

  @search_width 260
  # The search popup's rows at a time; a longer `tag:` list scrolls (QA B-363).
  @popup_rows 8
  @dropdown_width 220
  # Segments: 14 padding either side of a label at `font_size(:label)`
  # (Plex Mono advances 0.6 em), in a track with a 3 inset.
  @segment_pad 14
  @segment_inset 3
  @button_width 120
  @menu_icon 35
  @menu_count 1
  # How far a narrow window may squeeze the search field, then the Filter and
  # Sort boxes, so the toolbar and menubar fit down to about 950 px (QA B-043,
  # Q-009). A squeezed box shortens its label with "…"; its list keeps the
  # full width. The view switch is wider than the dropdown it replaced, so
  # the boxes give up more until they move out of the band (areas 5 and 3).
  @search_min 110
  @dropdown_min 106

  def filters, do: @filters
  def sorts, do: @sorts
  def views, do: @views

  @modifier_keys ~w(key_leftshift key_rightshift key_leftctrl key_rightctrl key_leftalt key_rightalt)a

  # How recent a blur must be to have come from the press that bumped
  # `held_opens` (QA B-274).
  @search_held_window_ms 400

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "ToolsBar needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame} = data, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    view = Scenic.PubSub.get(Sources.view()) || %{mode: :list}

    state = %{
      frame: frame,
      # Height between this bar and the status bar, so a list knows when it
      # would run off the bottom of a short window (QA B-086). nil: no limit.
      room_below: Map.get(data, :room_below),
      todos: todos,
      view: view,
      open_dropdown: nil,
      hover: nil,
      # The view segment under the pointer, drawn `text` while off (shell
      # spec §3), or nil.
      seg_hover: nil,
      # Where the pointer last was, so a scrim coming or going can relight
      # the segment under a pointer that has not moved (§7 item 10 (a)).
      pointer: nil,
      # What the search field holds RIGHT NOW — the snapshot's `search` lags
      # a cast round-trip, and suggestions must track keystrokes.
      bar_text: todos.search,
      # The field's text at mount. Its param must not change after that: a
      # changed param re-inits the TextField in place, which drops its focus
      # mid-typing. Later text reaches it through `sync_search/2`.
      search_seed: todos.search,
      # Texts the field has sent the store whose snapshot hasn't come back,
      # oldest first. Their echo must not be pushed back into the field: a
      # put moves its caret to the end, so a word typed mid-query scattered
      # (QA B-059), and a lagging echo could overwrite newer keystrokes.
      echoes: [],
      # Texts the bar has put into the field whose `:text_changed` hasn't
      # come back, oldest first. A put always reports itself, and that
      # report is the bar's own text, not typing: sent back to the store it
      # could undo a newer search, and two searches from elsewhere then
      # bounced between the store and the field forever (QA B-133).
      puts: [],
      # The popup row Down/Up has highlighted, or nil for the typed text.
      # Tab and Enter complete it (QA B-060).
      suggest_index: nil,
      # The first popup row drawn: the popup shows `@popup_rows` at a time
      # and the wheel or Down/Up past its edge moves it (QA B-363).
      suggest_top: 0,
      # True when the bar's text came from typing, false after a picked
      # suggestion or a text the store sent: a typed space offers no facets,
      # a picked value reopens them for the next token (QA B-136).
      typed?: false,
      # True once `+ add a filter` is pressed: a picked value shows the
      # results under that one row, and only this opens the facets over them
      # (QA Q-032). Any new text shuts them again.
      facets?: false,
      # The menubar's rows as first built. Every later change goes to the
      # live widget through `put_child`, and the graph keeps handing it this
      # same data: new data on a rebuild would `_update_` it back to a fresh
      # init, closing whatever menu was open.
      menus: build_menus(todos),
      # Where the open dropdown is, in this bar's coordinates, or nil.
      menu_shield: nil,
      # Whether a menubar menu is open. Not `menu_shield != nil`: a menu can
      # open without reporting bounds.
      menu_open?: false,
      # The open menu's area once one of its rows is picked, held for the
      # close that follows (QA B-224).
      menu_pick: nil,
      # A key that shut the menu, sent on when the menu says it has closed.
      menu_key: nil,
      # The one menu behind the three dots (T-97): whether it is open, and
      # the live row under the pointer.
      main_menu?: false,
      main_hover: nil,
      # Its zone list (T-97 part 2): open, scrolled by so many pixels, and
      # the zone under the pointer.
      zone_list?: false,
      zone_scroll: 0,
      zone_hover: nil
    }

    graph = render(state)

    scene =
      scene
      |> assign(state: state, graph: graph)
      |> push_graph(graph)
      |> size_search()
      |> assign(menu_dress: {state.frame.pin, menu_origin(state.frame), state.room_below})

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    # Requested, not positional, so the bar hears the pointer leave a
    # segment for anywhere, the list included. Only `:cursor_pos`: the
    # shapes carry `input: [:cursor_button]`, so requesting presses too
    # would deliver every click twice.
    :ok = request_input(scene, [:cursor_pos])
    {:ok, scene}
  end

  # ── store snapshots ───────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    old = scene.assigns.state.todos
    state = %{scene.assigns.state | todos: todos}

    scene =
      cond do
        old.search == todos.search ->
          assign(scene, state: state)

        echo?(state.echoes, todos.search) ->
          assign(scene, state: %{state | echoes: drop_through(state.echoes, todos.search)})

        true ->
          scene
          |> assign(
            state: %{state | bar_text: todos.search, echoes: [], typed?: false, facets?: false}
          )
          |> sync_search(todos.search)
      end

    state = scene.assigns.state
    announce_created(old, todos)

    # The dropdowns are primitives, so their selected label only changes
    # when the graph is rebuilt. That is cheap and safe: Scenic keys a child
    # by primitive position and merely `{:_update_, ...}`s the survivors, and
    # `draw_control/2` emits a fixed number of primitives so nothing after it
    # shifts. Rebuilding on every snapshot would still be wrong — it would
    # hand the search field an `initial_text` mid-typing — so it happens only
    # when the Filter box's label (`shown_filter/1`) or the sort actually
    # moved.
    if old.time_zone != todos.time_zone, do: sync_menus(scene, state)

    # The open suggestion popup is redrawn too when the snapshot changed what
    # it offers: another client's write must not leave a stale tag (QA B-131).
    offered = suggestions(%{state | todos: old})

    if shown_filter(old) == shown_filter(todos) and old.sort == todos.sort and
         offered == suggestions(state) and not main_stale?(state, old, state.view) do
      {:noreply, scene}
    else
      {:noreply, rerender(scene, keep_highlight(state, offered))}
    end
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state.view
    state = %{scene.assigns.state | view: view}
    scene = assign(scene, state: state)

    # An open menu does not survive a modal opening over it or the view
    # changing underneath it. The release must ride along: a capture with no
    # open list would eat every click in the app. Nothing else closes it — a
    # status message clearing used to drop the capture and forget the list
    # without redrawing it, leaving a dead menu over a list that hovered
    # (B-010). Both branches below rerender whenever this one closes.
    state =
      if state.open_dropdown != nil and (old.mode != view.mode or old.dialog != view.dialog) do
        release_input(scene)
        %{state | open_dropdown: nil, hover: nil}
      else
        state
      end

    # Hover follows where the pointer is (shell spec §3, §7 item 10 (a)): a
    # scrim coming up unlights the segment under a resting pointer, and one
    # going away lights it again, with no move. The rerender below covers it.
    state =
      if old.dialog != view.dialog,
        do: %{state | seg_hover: resting_seg_hover(state)},
        else: state

    scene = assign(scene, state: state)

    # So does a menubar menu: it holds the keyboard and its rows stay
    # pressable, so a press through "Quit TodoMe?" on its Delete row put up
    # "Delete this TODO?" in the question's place (QA F-019, T-86). Its
    # `:dropdown_closed` lets go of the keyboard.
    if state.menu_open? and view.dialog != nil and old.dialog != view.dialog,
      do: Scenic.Scene.put_child(scene, :menu_bar, {:close_menu})

    # The one menu too, and for the same reason: it is drawn over the band
    # and holds the keyboard. The rerender below takes the panel away.
    scene =
      if state.main_menu? and view.dialog != nil and old.dialog != view.dialog do
        :ok = release_input(scene)
        assign(scene, state: shut_zone_list(%{state | main_menu?: false, main_hover: nil}))
      else
        scene
      end

    state = scene.assigns.state

    # A focus flip to or from the search bar shows or hides the suggestion
    # popup — the focus_gained rerender alone races the view snapshot and
    # would draw the popup's gate before `view.focus` had become `:search`.
    focus_flip? = old.focus == :search != (view.focus == :search)

    # Before the details pane's `:open_held` (120 ms), after the field's own
    # `focus_lost`, whichever order the two land in.
    if Map.get(view, :held_opens, 0) != Map.get(old, :held_opens, 0),
      do: Process.send_after(self(), :search_held, 80)

    # Down and Up drive the popup, but the field only tells this bar about
    # Tab, Enter and Esc, so the bar listens to the keyboard itself for as
    # long as the search owns the focus (QA B-060).
    scene =
      cond do
        not focus_flip? ->
          scene

        view.focus == :search ->
          :ok = request_input(scene, [:key])
          scene

        true ->
          :ok = unrequest_input(scene, [:key])
          assign(scene, state: %{state | suggest_index: nil, suggest_top: 0})
      end

    state = scene.assigns.state

    if old.mode == view.mode and old.dialog == view.dialog and not focus_flip? and
         not main_stale?(state, state.todos, old) do
      {:noreply, scene}
    else
      {:noreply, rerender(scene, state)}
    end
  end

  def handle_info(:render_now, scene),
    do: {:noreply, scene |> render_now() |> size_search() |> resync_menus()}

  def handle_info({:end_pick_hold, ref}, scene),
    do: {:noreply, Dropdown.end_pick_hold(scene, ref)}

  # Only while the keys are still the bar's or nobody's: a pane field (or a
  # dialog) pressed inside the wait has taken them since, and keeps them
  # (QA B-429, the mirror of B-428).
  def handle_info(:refocus_search, %{assigns: %{state: %{view: view}}} = scene) do
    if Map.get(view, :focus) in [:list, :search] do
      Scenic.Scene.put_child(scene, :search_field, :focus)
      ViewStore.set_focus(:search)
    end

    {:noreply, scene}
  end

  # A press that opened nothing, or a switch refused over unsaved text, is
  # not a request to stop typing. If it blurred the bar while the editor is
  # open, `:list` takes no typing and the pane gives back only a field of
  # its own, so the bar takes the keys back. Ahead of the pane's own
  # `:open_held`, which then finds `:search` and leaves it (QA B-274).
  def handle_info(:search_held, %{assigns: %{state: %{view: view}}} = scene) do
    blurred_at = scene.assigns[:search_blurred_at]

    if view.editing? and Map.get(view, :dialog) == nil and view.focus in [:list, :search] and
         is_integer(blurred_at) and
         System.monotonic_time(:millisecond) - blurred_at < @search_held_window_ms do
      send(self(), :refocus_search)
    end

    {:noreply, scene}
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # The press that opened a menu blurred the search box just now (QA B-415).
  defp search_just_blurred?(scene) do
    blurred_at = scene.assigns[:search_blurred_at]

    is_integer(blurred_at) and
      System.monotonic_time(:millisecond) - blurred_at < @search_held_window_ms
  end

  # The New TODO dialog says "Created" before its write lands, so it can't
  # know whether the filter or a search will hide the TODO; here, with the
  # landed snapshot and the filter's label, the bar amends that message when
  # one does (QA B-023). Only the dialog's own message is amended, so a
  # create through the API (a seeder, `TodoMe.create/1`) says nothing.
  # Hydration seeds `old`, so a remount says nothing either.
  defp announce_created(%{last_created: uuid}, %{last_created: uuid}), do: :ok
  defp announce_created(_old, %{last_created: nil}), do: :ok

  defp announce_created(_old, %{last_created: uuid} = todos) do
    with %{title: title} = todo <- Enum.find(todos.all, &(&1.uuid == uuid)),
         reason when reason != "" <- hidden_by(uuid, todos) do
      created = NewTodoDialog.created_message(title, parent_title(todo, todos.all))
      ViewStore.amend_status(created, created <> reason)
    end

    :ok
  end

  # A subtask made through "New subtask…" names its parent (QA Q-025 a).
  defp parent_title(todo, all) do
    with parent when is_binary(parent) <- Subtasks.parent_uuid(todo),
         %{title: title} <- Enum.find(all, &(&1.uuid == parent)),
         do: title || "Untitled",
         else: (_top_level -> nil)
  end

  # A preset picked from the Filter box writes its query into the bar, so a
  # bar holding exactly a preset's query is that filter, named as the box
  # names it (`shown_filter/1`); only any other search is "the search" (QA
  # F-003).
  defp hidden_by(uuid, todos) do
    cond do
      Enum.any?(todos.visible, &(&1.uuid == uuid)) -> ""
      String.trim(todos.search) == "" -> ": hidden by the #{filter_name(todos.filter)} filter"
      shown_filter(todos) != :all -> ": hidden by the #{filter_name(shown_filter(todos))} filter"
      true -> ": hidden by the search"
    end
  end

  defp filter_name(filter) do
    case List.keyfind(@filters, filter, 1) do
      {label, _filter} -> label
      nil -> "current"
    end
  end

  # ── messages from the root scene ──────────────────────────────────────────

  # Rebuilding this component recreates every widget it owns — and kills any
  # that are still initialising, which is what a window resize at boot used to
  # do. Its controls are laid out from the left edge and keep their widths
  # down to about 1230 px, so most width changes only affect the background:
  # resize that in place and leave the widgets alone. A narrower window
  # squeezes the controls (`layout/1`), and only a change in that layout, or
  # in the height (which a fixed-height bar never sees), needs a rebuild.
  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    old = scene.assigns.state.frame
    state = %{scene.assigns.state | frame: frame}

    cond do
      frame.size == old.size ->
        {:noreply, assign(scene, state: state)}

      frame.size.height == old.size.height and layout(frame) == layout(old) ->
        graph =
          Graph.modify(scene.assigns.graph, :tools_background, fn primitive ->
            Scenic.Primitive.put(primitive, frame.size.box)
          end)

        {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}

      true ->
        # The band is laid out again under a pointer that may not move: the
        # segment now under it lights, not the one it was over (shell spec
        # §3, §7 item 10 (c)).
        state = %{state | seg_hover: resting_seg_hover(state)}
        graph = render(state)

        {:noreply,
         scene
         |> assign(state: state, graph: graph)
         |> push_graph(graph)
         |> size_search()
         |> resync_menus()}
    end
  end

  def handle_put({:room_below, room}, scene) do
    old = scene.assigns.state.room_below
    state = %{scene.assigns.state | room_below: room}

    # The menubar's menus stop above the status bar too, and scroll: the
    # Settings menu is ~600 px, and in a shorter window its last zones were
    # drawn past the bottom edge (QA B-312).
    if room != old,
      do: Scenic.Scene.put_child(scene, :menu_bar, {:set_theme, menu_height(room)})

    if state.open_dropdown == nil do
      {:noreply, assign(scene, state: state)}
    else
      graph = render(state)

      {:noreply,
       scene |> assign(state: state, graph: graph) |> push_graph(graph) |> resync_menus()}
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
  def handle_event({:text_changed, :search_field, text}, _from, scene) do
    state = scene.assigns.state

    # A pasted control character goes, as in every other field: kept, the
    # bar drew a box and the query matched nothing (QA B-444, B-443).
    clean = Validate.printable(text)

    # The field's report of the bar's own put goes no further (QA B-133).
    state =
      cond do
        text in state.puts -> %{state | puts: drop_through(state.puts, text)}
        clean != text -> state |> send_search(clean) |> put_cleaned_search(scene, text)
        true -> send_search(state, text)
      end

    text = clean

    # The field's echo of a picked suggestion repeats the bar's own text.
    state = %{
      state
      | bar_text: text,
        suggest_index: nil,
        suggest_top: 0,
        typed?: state.typed? or text != state.bar_text,
        facets?: state.facets? and text == state.bar_text
    }

    {:halt, rerender(scene, state)}
  end

  # A cut reports only the text it took: search for what the bar kept (QA B-114).
  def handle_event({:clipboard_cut, :search_field, _cut}, from, scene) do
    case FieldText.of(scene, :search_field) do
      nil -> {:halt, scene}
      text -> handle_event({:text_changed, :search_field, text}, from, scene)
    end
  end

  # Tab completes the highlighted suggestion, or the first: typing `sta`
  # then Tab gives `status:`, the way a shell completes (QA B-060). A
  # single-line field reports `{:tab_pressed, id, shift?}` since contrib
  # `e4534ee` (QA B-069); Shift+Tab completes nothing.
  def handle_event({:tab_pressed, :search_field, false}, from, scene),
    do: handle_event({:tab_pressed, :search_field}, from, scene)

  def handle_event({:tab_pressed, :search_field}, _from, scene) do
    state = scene.assigns.state

    case suggestions(state) do
      [] -> {:halt, scene}
      list -> {:halt, complete_suggestion(scene, Enum.at(list, state.suggest_index || 0))}
    end
  end

  # Back to the list, or to the editor when one is open: `:list` takes no
  # typing while editing (QA B-271, as the × since B-270).
  def handle_event({:escape_pressed, :search_field}, _from, scene) do
    ViewStore.set_focus(if scene.assigns.state.view.editing?, do: :details, else: :list)
    Scenic.Scene.put_child(scene, :search_field, :blur)
    {:halt, scene}
  end

  # Enter on a highlighted row takes it and keeps the bar; with nothing
  # highlighted it means "done searching" and goes back to the list.
  def handle_event({:enter_pressed, :search_field, _text}, _from, scene) do
    state = scene.assigns.state

    case state.suggest_index && Enum.at(suggestions(state), state.suggest_index) do
      nil ->
        # As Esc: the editor, when open, takes the keyboard back (QA B-273).
        ViewStore.set_focus(if state.view.editing?, do: :details, else: :list)
        Scenic.Scene.put_child(scene, :search_field, :blur)
        {:halt, scene}

      suggestion ->
        {:halt, complete_suggestion(scene, suggestion)}
    end
  end

  def handle_event({:focus_gained, :search_field}, _from, scene) do
    ViewStore.set_focus(:search)
    # A click focuses a field without its taking the `:codepoint` capture,
    # and blurs one without releasing it: a stale capture then swallows all
    # typing (QA B-069). `:focus` and `:blur` keep the capture with the focus.
    Scenic.Scene.put_child(scene, :search_field, :focus)
    # Rerender so the suggestion popup appears the moment the bar focuses —
    # an empty focused bar offers the whole facet vocabulary.
    {:halt, rerender(scene, scene.assigns.state)}
  end

  # A click anywhere else blurs the field. Unless that click already moved
  # the keyboard somewhere, it goes back to the list; otherwise the store
  # still said :search and every key was dead until Esc (QA B-015). A chosen
  # suggestion takes it back through :refocus_search.
  def handle_event({:focus_lost, :search_field}, _from, scene) do
    ViewStore.release_focus(:search)
    Scenic.Scene.put_child(scene, :search_field, :blur)
    {:halt, assign(scene, search_blurred_at: System.monotonic_time(:millisecond))}
  end

  # ── the menubar ───────────────────────────────────────────────────────────

  # Toggle rows report a value change, not a click, and leave the menu open;
  # a zone is a choice, so the menu closes on it.
  #
  # The widget has already flipped the pressed row's tick itself. A row
  # that was ticked is the choice in force, so the snapshot won't change
  # and the menus would never be rebuilt: it stayed unticked, and the menu
  # said nothing was in force (QA B-310). Putting the bar's rows back now
  # undoes that; a real change is drawn when its snapshot lands.
  def handle_event({:menu_value_changed, "tz:" <> zone, _checked?}, _from, scene) do
    TodoStore.set_time_zone(if zone == "system", do: :system, else: zone)
    Scenic.Scene.put_child(scene, :menu_bar, {:close_menu})
    sync_menus(scene, scene.assigns.state)
    {:halt, remember_menu_pick(scene)}
  end

  # While a menubar menu is open this bar holds the keyboard, so Esc closes
  # the menu and nothing else. IconMenu only *requests* keys, so its own Esc
  # used to run alongside the root's Back and close the pane underneath
  # (B-012). A toolbar list keeps its own capture: releasing here would kill
  # it (B-010), and the click that opens one closes the other anyway.
  #
  # A menu that opens from closed was opened by a press on its icon: the
  # second press of a double-click there would close it again (B-156).
  #
  # The wheel is held too, and dropped: the list pane requests it for the
  # whole window, so it scrolled the rows under the open menu (QA B-278).
  def handle_event({:dropdown_opened, menu_id, bounds}, _from, scene) do
    state = scene.assigns.state
    if state.open_dropdown == nil, do: :ok = capture_input(scene, [:key, :cursor_scroll])

    scene =
      case not state.menu_open? and icon_area(state, menu_id) do
        {_, _, _, _} = area -> Dropdown.hold_after_open(scene, area)
        _ -> scene
      end

    # Opened by a press that took the keyboard from the search box: an Esc
    # that shuts it hands the keyboard back there (QA B-415).
    from_search? =
      if state.menu_open?,
        do: scene.assigns[:menu_from_search?] == true,
        else: state.view.focus == :search or search_just_blurred?(scene)

    scene = assign(scene, state: %{state | menu_open?: true, menu_pick: nil})
    {:cont, {:menu_opened}, shield(assign(scene, menu_from_search?: from_search?), bounds)}
  end

  # A picked row's hold starts after the release here, which would end it.
  def handle_event({:dropdown_closed}, _from, scene) do
    state = scene.assigns.state
    if state.open_dropdown == nil, do: :ok = release_input(scene)

    # The menu let go of the keyboard just before saying so. A key that shut
    # it, sent on any earlier, reached the menu and was dropped (QA B-413).
    if state.menu_key, do: Scenic.ViewPort.Input.send(scene.viewport, {:key, state.menu_key})
    scene = assign(scene, state: %{state | menu_open?: false, menu_pick: nil, menu_key: nil})

    # Shut with nothing picked and no key to pass on (Esc, or a press
    # outside): the search box it was opened from gets the keyboard back
    # (QA B-415). A key that shut it keeps B-413's route.
    if scene.assigns[:menu_from_search?] == true and state.menu_pick == nil and
         state.menu_key == nil and Map.get(state.view, :dialog) == nil and
         not state.view.editing?,
       do: send(self(), :refocus_search)

    scene = assign(scene, menu_from_search?: false)

    scene =
      case state.menu_pick do
        {_, _, _, _} = area when state.open_dropdown == nil ->
          Dropdown.hold_after_menu_pick(scene, area)

        _ ->
          scene
      end

    # The click that opened the menu blurred any editor field under focus;
    # the root, which owns focus, hands it back (QA B-099).
    {:cont, {:menu_closed}, shield(scene, nil)}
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
  defp render(%{frame: frame, todos: _todos} = state) do
    height = Theme.height(:control)
    y = (frame.size.height - height) / 2
    clear_width = 32

    # The search field is built @search_width wide whatever the layout, and
    # `size_search/1` narrows it in place (QA B-340).
    %{search_x: search_x, search_width: search_width, clear_x: clear_x, new_x: new_x} =
      at = layout(frame)

    {menu_x, menu_y} = menu_origin(frame)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :tools_background,
      fill: Theme.color(:bar),
      input: [:cursor_button]
    )
    |> NamedComponent.add(
      TextField,
      %{
        # Positioned by translate, not by the frame's pin: the widget lays
        # out from the frame's size only.
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {@search_width, height}}),
        id: :search_field,
        mode: :single_line,
        input_mode: :direct,
        # Focused only by a press the hit test gives it, never one on a
        # dialog or scrim drawn over it (T-122, T-123, T-85, T-110).
        hit_test_press: true,
        initial_text: state.search_seed,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :search_field,
      translate: {search_x, y}
    )
    |> Button.draw(
      id: :clear_search,
      label: "x",
      at: {clear_x, y},
      width: clear_width,
      height: height
    )
    |> Dropdown.draw_control(dropdown_opts(state, :filter_select))
    |> Dropdown.draw_control(dropdown_opts(state, :sort_select))
    |> draw_view_switch(state.view.mode, state.seg_hover, at, y, height)
    # The band's primary button (shell spec §2 item 5). Its 140 width and
    # 32 height stay until the type scale lands (T-53, shell spec §7 item 9).
    |> Button.draw(
      id: :new_todo,
      label: "+ New TODO",
      at: {new_x, y},
      width: @button_width + 20,
      height: height,
      variant: :primary,
      font_size: Theme.font_size(:body)
    )
    # Sized to the open dropdown by `shield/2`; nothing until then.
    |> Scenic.Primitives.rect({0, 0},
      id: :menu_shield,
      fill: :clear,
      input: [:cursor_button],
      translate: {menu_x, menu_y}
    )
    |> NamedComponent.add(
      IconMenu,
      %{
        # The frame's pin is the widget's SCREEN position — it registers its
        # semantic elements from it — while the translate places it in this
        # bar's own coordinates. Quillex passes both the same way.
        frame:
          Widgex.Frame.new(%{
            pin: {frame.pin.x + menu_x, frame.pin.y + menu_y},
            size: {@menu_icon * @menu_count, @menu_icon}
          }),
        menus: state.menus,
        show_shortcuts: true,
        theme: menu_theme(state.room_below)
      },
      id: :menu_bar,
      translate: {menu_x, menu_y}
    )
    |> bar_hint(state, search_x, search_width, y, height)
    |> bar_suggestions(state, search_x, y + height + 2)
    |> draw_main_menu(state, at)
    |> Dropdown.draw_overlay(open_dropdown_opts(state))
  end

  # The three dots at the band's right edge and, open, the one menu under
  # them, right edges aligned (T-97, shell spec §2).
  defp draw_main_menu(graph, %{main_menu?: true} = state, %{dots_x: x}) do
    graph
    # Under the button and the panel, over the rest of the band: a press
    # anywhere but the menu lands here and closes it.
    |> Scenic.Primitives.rect({8000, 8000},
      id: :main_menu_outside,
      input: [:cursor_button],
      fill: :clear,
      translate: {-4000, -4000}
    )
    |> MainMenu.draw_button({x, main_button_y(state)}, true)
    |> MainMenu.draw_panel(main_model(state), main_corner(state), main_lit_row(state))
    |> draw_zone_list(state)
  end

  defp draw_main_menu(graph, state, %{dots_x: x}),
    do: MainMenu.draw_button(graph, {x, main_button_y(state)}, main_lit?(state, x))

  # While the zone list is open its row stays lit (DESIGN.md "Menu").
  defp main_lit_row(state), do: MainMenu.lit_rows(state.zone_list?, state.main_hover)

  defp draw_zone_list(graph, %{zone_list?: true} = state) do
    MainMenu.draw_zone_list(
      graph,
      zone_rows(state),
      zone_corner(state),
      zone_room(state),
      state.zone_scroll,
      state.zone_hover
    )
  end

  defp draw_zone_list(graph, _state), do: graph

  defp main_button_y(state), do: (state.frame.size.height - MainMenu.button_size()) / 2

  defp main_lit?(%{main_menu?: true}, _x), do: true

  defp main_lit?(%{pointer: {_px, _py} = point} = state, _x), do: over_dots?(state, point)
  defp main_lit?(_state, _x), do: false

  defp in_band?(%{frame: frame}, {cx, cy}),
    do: cx >= 0 and cx < frame.size.width and cy >= 0 and cy < frame.size.height

  defp dots_area(state) do
    x = layout(state.frame).dots_x
    y = main_button_y(state)
    size = MainMenu.button_size()
    {x, y, x + size, y + size}
  end

  # Whether a point in this bar's coordinates is on the three dots.
  defp over_dots?(state, {px, py}) do
    x = layout(state.frame).dots_x
    y = main_button_y(state)
    size = MainMenu.button_size()
    px >= x and px < x + size and py >= y and py < y + size
  end

  defp main_model(state), do: MainMenu.model(state.todos, state.view)

  # The menu's top-right corner, in this bar's coordinates: on the button's
  # right edge, 46 from the window's top (shell spec §2).
  defp main_corner(state),
    do: {layout(state.frame).dots_x + MainMenu.button_size(), 46 - state.frame.pin.y}

  # A muted prompt in the empty bar — the first breadcrumb toward the query
  # language for anyone who has never opened the popup.
  defp bar_hint(graph, %{bar_text: text}, x, width, y, height) when text in [nil, ""] do
    Scenic.Primitives.text(graph, hint_text("search — try tag: status: due:<7d", width - 16),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x + 8, y + height - 11}
    )
  end

  defp bar_hint(graph, _state, _x, _width, _y, _height), do: graph

  # A squeezed field cuts its hint short rather than running it under the ×.
  defp hint_text(hint, available) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    # `FontMetrics.shorten/5` keeps room for its "…" even when the hint
    # fits: at 1680 it read "…due:<7…" (QA B-384).
    with true <- FontMetrics.width(hint, size, metrics) > available,
         shortened when is_binary(shortened) <-
           FontMetrics.shorten(hint, available, size, metrics, terminator: "…") do
      # A cut at a space read "status: …", a gap before the "…" (QA B-256).
      if shortened == hint, do: hint, else: String.replace(shortened, ~r/\s+…$/u, "…")
    else
      _fits_or_unmeasurable -> hint
    end
  end

  # The two-stage completion popup: facets for a bare fragment, values after
  # the colon. Visible only while the bar owns the focus, so it never sits
  # over the list uninvited. Suggestions come from `Core.QueryLang.suggest/2`
  # — the GUI renders rows and inserts completions, nothing more.
  defp bar_suggestions(graph, %{view: %{focus: :search}} = state, x, top) do
    case suggestions(state) do
      [] ->
        graph

      # After a picked value: one muted row, so the results stay in view
      # (QA Q-032). It stops above the first row's title, not five rows down.
      [{:add_filter, label, _hint}] ->
        highlighted? = state.suggest_index == 0

        graph
        |> Scenic.Primitives.rect({160, 22},
          id: {:bar_suggest, :add_filter},
          fill: Theme.color(if highlighted?, do: :cursor, else: :panel),
          stroke: {1, Theme.color(if highlighted?, do: :accent, else: :surface_raised)},
          input: [:cursor_button],
          translate: {x, top}
        )
        |> Scenic.Primitives.text(label,
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x + 10, top + 15}
        )

      suggestions ->
        row_h = 26
        width = 380
        footer_h = 18
        count = length(suggestions)
        first = suggest_top(state.suggest_top, count)
        shown = Enum.slice(suggestions, first, @popup_rows)
        rows_h = length(shown) * row_h
        height = rows_h + 4 + footer_h

        # The wheel over the popup is its own: it scrolls a long `tag:` list
        # and never the TODO list underneath, which requests the wheel for
        # the whole window (QA B-363, as B-278 for the toolbar's lists).
        graph
        |> Scenic.Primitives.rect({width, height},
          id: :bar_suggest_wheel,
          fill: Theme.color(:panel),
          stroke: {1, Theme.color(:accent)},
          input: [:cursor_scroll],
          translate: {x, top}
        )
        |> then(fn g ->
          shown
          |> Enum.with_index(first)
          |> Enum.reduce(g, fn {{insert, label, hint}, index}, acc ->
            row_y = top + 2 + (index - first) * row_h
            highlighted? = index == state.suggest_index

            acc
            |> Scenic.Primitives.rect({width - 4, row_h - 2},
              id: {:bar_suggest, insert},
              fill: Theme.color(if highlighted?, do: :cursor, else: :surface_raised),
              stroke: {1, Theme.color(if highlighted?, do: :accent, else: :surface_raised)},
              input: [:cursor_button],
              translate: {x + 2, row_y}
            )
            # A label is cut short of the hint column, or of the popup's edge
            # when it has no hint: a long `tag:` label ran out over the list.
            |> Scenic.Primitives.text(hint_text(label, label_room(hint, width)),
              font: Theme.font_name(),
              font_size: Theme.font_size(:small),
              fill: Theme.color(:text),
              translate: {x + 10, row_y + 17}
            )
            |> suggestion_hint(hint, x + 110, row_y + 17)
          end)
        end)
        # The popup says what Tab does, because only it knows Tab would do
        # anything: the status bar can't tell an empty popup from a full one
        # (QA B-162).
        |> Scenic.Primitives.text("tab complete    up/down choose" <> window_note(first, count),
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x + 10, top + 2 + rows_h + footer_h - 4}
        )
    end
  end

  defp bar_suggestions(graph, _state, _x, _top), do: graph

  # The first row shown, kept so that a long list always fills the popup.
  defp suggest_top(top, count), do: top |> min(count - @popup_rows) |> max(0)

  # Which rows of how many, once the popup can't show them all.
  defp window_note(_first, count) when count <= @popup_rows, do: ""

  defp window_note(first, count),
    do: "    #{first + 1}-#{first + @popup_rows} of #{count}"

  # From the label's x (10 px in) to the hint's (110 px in), or to 10 px
  # short of the popup's right edge.
  defp label_room("", width), do: width - 20
  defp label_room(_hint, _width), do: 92

  defp suggestions(%{view: %{focus: :search}} = state) do
    vocab = %{tags: live_tags(state.todos)}

    TodoMe.Core.QueryLang.suggest(state.bar_text || "", vocab,
      typed?: state.typed?,
      facets?: state.facets?
    )
  end

  defp suggestions(_state), do: []

  # A keyboard completion, Tab or Enter: the field keeps the focus, so there
  # is no blur to undo, unlike a click on a row.
  defp complete_suggestion(scene, {:add_filter, _label, _hint}),
    do:
      rerender(scene, %{scene.assigns.state | facets?: true, suggest_index: nil, suggest_top: 0})

  defp complete_suggestion(scene, {insert, _label, _hint}) do
    state = scene.assigns.state
    completed = completed_text(state, insert)
    state = state |> send_search(completed) |> put_search(scene, completed)

    rerender(scene, %{
      state
      | bar_text: completed,
        suggest_index: nil,
        suggest_top: 0,
        typed?: false,
        facets?: false
    })
  end

  defp completed_text(state, insert),
    do: TodoMe.Core.QueryLang.complete(state.bar_text || "", insert)

  defp move_suggestion(scene, state, step) do
    count = length(suggestions(state))

    index =
      case state.suggest_index do
        _any when count == 0 -> nil
        nil when step > 0 -> 0
        nil -> nil
        0 when step < 0 -> nil
        index -> min(index + step, count - 1)
      end

    if index == state.suggest_index,
      do: scene,
      else: rerender(scene, %{state | suggest_index: index, suggest_top: follow(state, index)})
  end

  # The window moves just enough to keep the highlighted row in it.
  defp follow(%{suggest_top: top}, nil), do: top
  defp follow(%{suggest_top: top}, index) when index < top, do: index

  defp follow(%{suggest_top: top}, index) when index >= top + @popup_rows,
    do: index - @popup_rows + 1

  defp follow(%{suggest_top: top}, _index), do: top

  # When a snapshot redraws the popup, the lit row follows its suggestion
  # or goes out with it: kept by number, a removed label left it past the
  # end of the list, and Tab then completed nothing and crashed the bar
  # (QA B-388).
  defp keep_highlight(%{suggest_index: nil} = state, _offered), do: state

  defp keep_highlight(state, offered) do
    lit = Enum.at(offered, state.suggest_index)
    index = lit && Enum.find_index(suggestions(state), &(&1 == lit))
    %{state | suggest_index: index, suggest_top: follow(state, index)}
  end

  defp suggestion_hint(graph, "", _x, _y), do: graph

  defp suggestion_hint(graph, hint, x, y) do
    Scenic.Primitives.text(graph, String.slice(hint, 0, 40),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, y}
    )
  end

  defp live_tags(%{all: todos}), do: Tags.vocabulary(todos)

  defp live_tags(_todos), do: []

  # Geometry for one dropdown, shared by the drawing and by the hit-testing
  # so the two cannot drift apart.
  defp dropdown_opts(%{frame: frame, todos: todos} = state, id) do
    %{open_dropdown: open, hover: hover} = state
    height = Theme.height(:control)
    y = (frame.size.height - height) / 2
    at = layout(frame)

    {x, width, list_width, items, selected} =
      case id do
        :filter_select ->
          {at.filter_x, at.filter_width, @dropdown_width, @filters, shown_filter(todos)}

        :sort_select ->
          {at.sort_x, at.sort_width, @dropdown_width, @sorts, todos.sort}
      end

    [
      id: id,
      items: items,
      selected: selected,
      at: {x, y},
      width: width,
      list_width: list_width,
      open?: open == id,
      hover: hover,
      frame: frame,
      direction: list_direction(state, y, length(items))
    ]
  end

  # The bar sits at the top of the window, but in a short one the fourteen
  # filter presets run past the status bar (QA B-086). Then the list may
  # cover the bar and the title above it — `frame.pin.y` is the bar's screen
  # y — so the window's top is the limit, not the bar's.
  defp list_direction(%{room_below: nil}, _y, _count), do: :down

  defp list_direction(%{frame: frame, room_below: below}, y, count) do
    above = frame.pin.y

    case Dropdown.direction_for(above + y, count, above + frame.size.height + below) do
      {:at, top} -> {:at, top - above}
      up_or_down -> up_or_down
    end
  end

  defp open_dropdown_opts(%{open_dropdown: nil}), do: nil
  defp open_dropdown_opts(state), do: dropdown_opts(state, state.open_dropdown)

  # Positional input: the primitives carry `input:`, so the component must
  # NOT also request :cursor_button, or every click arrives twice (todo_app's
  # moduledoc documents this trap).
  @impl Scenic.Scene
  # Just after a pick every press arrives captured: see `Dropdown.hold_after_pick/2`.
  def handle_input(
        {:cursor_button, press},
        _context,
        %{assigns: %{pick_hold: {_, _}, state: %{open_dropdown: nil}}} = scene
      ),
      do: {:noreply, Dropdown.held_press(scene, press)}

  # The three dots (T-97). Under a dialog they do nothing, as the segments
  # (T-103's guard, shell spec §7 item 7). Only while every list is shut: a
  # captured press still arrives with its id, and this clause opened the menu
  # over a Sort list that stayed open (QA B-420). With a list open the
  # captured clause below shuts it and sends the press on.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, _coords}},
        :main_menu_button,
        %{assigns: %{state: %{open_dropdown: nil}}} = scene
      ) do
    state = scene.assigns.state

    cond do
      state.view.dialog != nil -> {:noreply, scene}
      state.main_menu? -> {:noreply, close_main_menu(scene)}
      # The second press of a double-click on the dots would shut the menu
      # the first opened, as on a menubar icon (QA B-156).
      true -> {:noreply, scene |> open_main_menu() |> Dropdown.hold_after_open(dots_area(state))}
    end
  end

  # A live row runs its command as its key would, and the menu closes; a
  # grey row does nothing and the menu stays (DESIGN.md "Menu", T-42).
  # Time zone opens its list beside the menu, or shuts it; the menu stays.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, _coords}},
        {:main_menu_row, :time_zone},
        %{assigns: %{state: %{main_menu?: true} = state}} = scene
      ) do
    state =
      if state.zone_list?,
        do: shut_zone_list(state),
        else: %{state | zone_list?: true, zone_scroll: 0}

    {:noreply, rerender(scene, state)}
  end

  # A zone applies, saves itself (T-96's cast) and closes both lists.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, _coords}},
        {:main_menu_zone, zone},
        %{assigns: %{state: %{main_menu?: true, zone_list?: true} = state}} = scene
      ) do
    # The second press of a double-click lands where the list was (QA B-224).
    {zr, zt} = zone_corner(state)

    zone_area =
      {zr - MainMenu.zone_width(), zt, zr,
       zt + MainMenu.zone_list_height(zone_rows(state), zone_room(state))}

    TodoStore.set_time_zone(zone)

    scene =
      scene
      |> close_main_menu()
      |> Dropdown.hold_after_menu_pick(zone_area)

    ViewStore.keep_typing()
    {:noreply, scene}
  end

  def handle_input({:cursor_button, _press}, :main_menu_zone_list, scene), do: {:noreply, scene}

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:main_menu_row, id}, scene) do
    state = scene.assigns.state

    case Enum.find(main_model(state).rows, &match?(%{id: ^id}, &1)) do
      %{enabled?: true} ->
        # The second press of a double-click lands where the menu was: the
        # panel's area is held, as a menubar menu's is (QA B-224).
        scene = scene |> close_main_menu() |> Dropdown.hold_after_menu_pick(main_area(state))
        menu_action(Atom.to_string(id), state)
        ViewStore.keep_typing()
        {:noreply, scene}

      _grey ->
        {:noreply, scene}
    end
  end

  def handle_input({:cursor_button, _press}, :main_menu_panel, scene), do: {:noreply, scene}

  # A press outside the open menu closes it and does nothing else, unless it
  # is on another band control: that one closes the menu and acts, in one
  # press (shell spec §4, QA B-420). The shield is over the whole band, so
  # the press goes on to the viewport once the shield is gone, in screen
  # coordinates; the redraw and the re-send are casts from this one process,
  # so they land in order.
  def handle_input(
        {:cursor_button, {:btn_left, 1, mods, {cx, cy} = coords}},
        :main_menu_outside,
        scene
      ) do
    state = scene.assigns.state

    if in_band?(state, coords) do
      scene = close_main_menu(scene)
      screen = {cx + state.frame.pin.x, cy + state.frame.pin.y}
      Scenic.ViewPort.Input.send(scene.viewport, {:cursor_button, {:btn_left, 1, mods, screen}})
      {:noreply, scene}
    else
      {:noreply, shut_main_menu(scene)}
    end
  end

  def handle_input({:cursor_button, _press}, :main_menu_outside, scene), do: {:noreply, scene}

  # While the one menu is open this bar holds the keyboard, as for a toolbar
  # list (B-012): Esc closes the menu and nothing else; any other key closes
  # it and goes on to the viewport, so its own key still works (B-413).
  def handle_input(
        {:key, {key, 1, _mods} = key_input},
        _context,
        %{assigns: %{state: %{main_menu?: true}}} = scene
      )
      when key not in @modifier_keys do
    if key == :key_esc do
      {:noreply, shut_main_menu(scene)}
    else
      scene = close_main_menu(scene)
      Scenic.ViewPort.Input.send(scene.viewport, {:key, key_input})
      {:noreply, scene}
    end
  end

  def handle_input({:key, _key}, _context, %{assigns: %{state: %{main_menu?: true}}} = scene),
    do: {:noreply, scene}

  # The wheel scrolls the open zone list, a row a notch; Scenic's wheel is
  # positive-up (shell spec §2: 20 rows don't fit a 640-high window).
  def handle_input(
        {:cursor_scroll, {{_dx, dy}, coords}},
        _context,
        %{assigns: %{state: %{main_menu?: true, zone_list?: true} = state}} = scene
      )
      when dy != 0 do
    row = MainMenu.row_height()
    step = if dy > 0, do: -row * max(round(dy), 1), else: row * max(round(-dy), 1)

    scroll =
      MainMenu.clamp_zone_scroll(zone_rows(state), zone_room(state), state.zone_scroll + step)

    if scroll == state.zone_scroll do
      {:noreply, scene}
    else
      state = %{state | zone_scroll: scroll}
      {:noreply, rerender(scene, %{state | zone_hover: zone_hover(state, coords)})}
    end
  end

  # Nothing in the band answers under a dialog (shell spec §3). The scrim
  # normally takes the press, but it is drawn after the store says the dialog
  # is up, and a press in that gap reached the segment and switched the view
  # under the dialog (QA F-028, T-103). So the store, not the paint order, is
  # the guarantee.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in @segment_ids and scene.assigns.state.view.dialog != nil,
      do: {:noreply, scene}

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in @segment_ids do
    show_view(@segment_modes[id])
    # The press blurred the editor's field while focus stays `:details`; the
    # View dropdown's close refocused it (QA B-099), so this must too, or a
    # draft typed before the switch is lost to Ctrl+S (spex 68, QA B-153).
    ViewStore.keep_typing()
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :new_todo, scene) do
    ViewStore.open_dialog(:new_todo)
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :clear_search, scene) do
    # With a list open the press arrives captured but still carries this id,
    # so shut the list here or it stays open over the cleared search (QA
    # B-418). Plain close: no B-415 refocus, the clear decides focus below.
    scene =
      if scene.assigns.state.open_dropdown, do: close_dropdown(scene), else: scene

    # The store owns the query; the field is a separate copy of it, so it has
    # to be told as well or the box keeps showing a search that is over.
    state = scene.assigns.state |> send_search("") |> put_search(scene, "")
    # The press blurred the search, and `:list` takes no typing while the
    # editor is open: the keyboard goes back to the editor (QA B-270).
    if state.view.editing?, do: ViewStore.set_focus(:details)
    {:noreply, assign(scene, state: state)}
  end

  # `+ add a filter` opens the facets in place; the refocus is the same race
  # as a picked row's, below. The facets are drawn where it was, and a picked
  # row's values where it was, so a double-click's second press took the row
  # that replaced it, `tag:` or `status:untriaged` (QA B-334): the pointer is
  # held there for the rest of the double-click.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        {:bar_suggest, :add_filter},
        scene
      ) do
    Process.send_after(self(), :refocus_search, 80)
    state = scene.assigns.state

    {:noreply,
     scene
     |> rerender(%{state | facets?: true, suggest_index: nil, suggest_top: 0})
     |> Dropdown.hold_after_pick(coords)}
  end

  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        {:bar_suggest, insert},
        scene
      ) do
    state = scene.assigns.state
    completed = completed_text(state, insert)
    state = state |> send_search(completed) |> put_search(scene, completed)

    # The refocus must land AFTER the field's own blur: the same press that
    # chose this suggestion is also delivered to the TextField's global input
    # request, which reads it as click-outside and blurs — in whichever order
    # the two deliveries drain. A deferred focus always wins the race.
    Process.send_after(self(), :refocus_search, 80)

    {:noreply,
     scene
     |> rerender(%{
       state
       | bar_text: completed,
         suggest_index: nil,
         suggest_top: 0,
         typed?: false,
         facets?: false
     })
     |> Dropdown.hold_after_pick(coords)}
  end

  # The bar's bare stretches open nothing, but a press there blurred the
  # field being typed in (QA B-185). With a list open, presses arrive
  # captured and close it (below).
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, _coords}},
        :tools_background,
        %{assigns: %{state: %{open_dropdown: nil}}} = scene
      ) do
    ViewStore.keep_typing()
    {:noreply, scene}
  end

  # A positional press on a closed control opens its list, and from that
  # moment until it closes this component holds an input capture — see
  # `Dropdown`'s moduledoc. Capture is what makes hover work (every
  # `:cursor_pos` arrives here, hit-test or no) and what stops the list pane's
  # requested input hovering the rows underneath the open menu.
  # Positional presses on the shield are the dropdown's; the widget already
  # has them through its own request. Swallow.
  def handle_input({:cursor_button, _button}, :menu_shield, scene), do: {:noreply, scene}

  # Only while every list is shut: a captured press over one of the bar's own
  # primitives still arrives with its id, so this clause took a second press
  # on an open list's box and opened it again (QA B-417). With a list open
  # the captured clause below shuts it or switches lists.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, _coords}},
        id,
        %{assigns: %{state: %{open_dropdown: nil}}} = scene
      )
      when id in @dropdowns do
    {:noreply, open_dropdown(scene, id)}
  end

  # ── while a list is open, everything arrives captured (context nil) ───────

  def handle_input(
        {:cursor_button, {:btn_left, 1, mods, coords}},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = scene.assigns.state
    opts = dropdown_opts(state, open)
    other = other_control_at(state, coords)

    cond do
      index = Dropdown.option_at(opts, coords) ->
        case Dropdown.value_at(Keyword.fetch!(opts, :items), index) do
          nil -> :ok
          value -> apply_choice(open, value)
        end

        {:noreply, scene |> close_dropdown() |> Dropdown.hold_after_pick(coords)}

      Dropdown.over_control?(opts, coords) ->
        {:noreply, close_dropdown(scene, :dismissed)}

      other != nil ->
        # Pressing the sibling control switches menus in one click, the way
        # every menu bar since 1984 has worked.
        from_search? = scene.assigns[:list_from_search?] == true
        {:noreply, scene |> close_dropdown() |> open_dropdown(other, from_search?)}

      # The menubar's icons sit in this bar too, so one press switches to a
      # menu as well, and a press in the search box focuses it with the caret
      # under the press. Neither the menubar nor the search's field hears a
      # captured press: the menu took a second press (QA B-420), and the
      # letters typed next went to the list as shortcuts (QA B-419), or with
      # the box refocused, to wherever its caret had been (QA B-421). Once
      # the capture is released the press goes on to the viewport, in screen
      # coordinates, to route as if no list had been open; the release and
      # the re-send are casts from this one process, so they land in order.
      menu_icon_at(state, coords) != nil or over_dots?(state, coords) or
        over_search?(state, coords) or view_segment_at(state, coords) != nil ->
        scene = close_dropdown(scene)
        {cx, cy} = coords
        screen = {cx + state.frame.pin.x, cy + state.frame.pin.y}
        Scenic.ViewPort.Input.send(scene.viewport, {:cursor_button, {:btn_left, 1, mods, screen}})
        {:noreply, scene}

      true ->
        {:noreply, close_dropdown(scene, :dismissed)}
    end
  end

  def handle_input(
        {:cursor_pos, coords},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = %{scene.assigns.state | pointer: coords}
    hover = Dropdown.option_at(dropdown_opts(state, open), coords)

    if hover == state.hover,
      do: {:noreply, assign(scene, state: state)},
      else: {:noreply, rerender(scene, %{state | hover: hover})}
  end

  # While a list is open the keyboard is captured with the pointer, so Esc
  # closes the list and does nothing else; it used to reach the root as
  # Back and close the details pane under a list that stayed open (B-012).
  # Any other key closes the list and goes back to the viewport to route as
  # usual, so Tab still switches the view. The release and the re-send are
  # casts from this one process, so they land in that order. A bare modifier
  # neither closes the list nor reaches anyone.
  def handle_input(
        {:key, {key, 1, _mods} = key_input},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) and key not in @modifier_keys do
    scene = close_dropdown(scene, if(key == :key_esc, do: :dismissed, else: :closed))
    if key != :key_esc, do: Scenic.ViewPort.Input.send(scene.viewport, {:key, key_input})
    {:noreply, scene}
  end

  # A menubar menu is open (see the `:dropdown_opened` handler): the same
  # rule as a toolbar list, but the key goes on from the menu's
  # `:dropdown_closed`, as the menu holds the keyboard too until then.
  def handle_input(
        {:key, {key, 1, _mods} = key_input},
        _context,
        %{assigns: %{state: %{open_dropdown: nil, menu_open?: true} = state}} = scene
      )
      when key not in @modifier_keys do
    :ok = release_input(scene)
    Scenic.Scene.put_child(scene, :menu_bar, {:close_menu})
    menu_key = if key != :key_esc, do: key_input
    {:noreply, assign(scene, state: %{state | menu_key: menu_key})}
  end

  # Requested while the search owns the focus: Down and Up walk the popup's
  # highlight, press and repeat. Up from the first row returns to the typed
  # text (QA B-060).
  def handle_input(
        {:key, {key, action, _mods}},
        _context,
        %{assigns: %{state: %{open_dropdown: nil, menu_open?: false} = state}} = scene
      )
      when key in [:key_down, :key_up] and action in [1, 2] do
    {:noreply, move_suggestion(scene, state, if(key == :key_down, do: 1, else: -1))}
  end

  # Likewise Ctrl+Z and Ctrl+Shift+Z undo and redo in the search field,
  # which binds them only when `:store_backed`; its `text_changed` then
  # carries the search to the store as typing does (QA B-160).
  # Stays, and the field is opened without contrib's `undo_keys`: this is
  # what keeps undo off while a dropdown or the menu is open (T-75).
  def handle_input(
        {:key, {:key_z, 1, mods}},
        _context,
        %{assigns: %{state: %{open_dropdown: nil, menu_open?: false}}} = scene
      )
      when mods in [[:ctrl], [:ctrl, :shift], [:shift, :ctrl]] do
    action = if :shift in mods, do: :redo, else: :undo
    Scenic.Scene.put_child(scene, :search_field, {:action, action})
    {:noreply, scene}
  end

  # Scenic's wheel is positive-up: up shows earlier rows, a row a notch.
  def handle_input(
        {:cursor_scroll, {{_dx, dy}, _coords}},
        :bar_suggest_wheel,
        %{assigns: %{state: %{open_dropdown: nil, menu_open?: false} = state}} = scene
      )
      when dy != 0 do
    count = length(suggestions(state))
    first = suggest_top(state.suggest_top, count)
    rows = if dy > 0, do: -max(round(dy), 1), else: max(round(-dy), 1)
    top = suggest_top(first + rows, count)

    if top == first,
      do: {:noreply, scene},
      else: {:noreply, rerender(scene, %{state | suggest_top: top})}
  end

  # Hover on a view segment (shell spec §3, §7 item 10). Under a dialog's
  # scrim nothing in the band hovers, as a press there does nothing.
  def handle_input(
        {:cursor_pos, coords},
        _context,
        %{assigns: %{state: %{open_dropdown: nil} = state}} = scene
      ) do
    was_lit? = main_lit?(state, layout(state.frame).dots_x)
    state = %{state | pointer: coords}
    hover = resting_seg_hover(state)
    main_hover = main_hover(state, coords)
    zone_hover = zone_hover(state, coords)

    if hover == state.seg_hover and main_hover == state.main_hover and
         zone_hover == state.zone_hover and
         was_lit? == main_lit?(state, layout(state.frame).dots_x),
       do: {:noreply, assign(scene, state: state)},
       else:
         {:noreply,
          rerender(scene, %{
            state
            | seg_hover: hover,
              main_hover: main_hover,
              zone_hover: zone_hover
          })}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # The open panel in this bar's coordinates, `{left, top, right, bottom}`.
  defp main_area(state) do
    {right, top} = main_corner(state)
    {right - MainMenu.width(), top, right, top + MainMenu.height(main_model(state))}
  end

  defp main_hover(%{main_menu?: true} = state, coords),
    do: MainMenu.row_at(main_model(state), main_corner(state), coords)

  defp main_hover(_state, _coords), do: nil

  # The menu holds the keyboard and the wheel. The list pane requests the
  # wheel for the whole window, so the rows slid under an open menu (QA
  # B-278); a captured turn falls to this bar's catch-all and is dropped.
  #
  # The root hears it open and close, as for a menubar menu: the press on the
  # dots blurred the editor's field, and the close hands it back (QA B-099).
  defp open_main_menu(scene) do
    :ok = capture_input(scene, [:key, :cursor_scroll])
    send_parent_event(scene, {:menu_opened})
    state = scene.assigns.state
    from_search? = state.view.focus == :search or search_just_blurred?(scene)

    scene
    |> assign(main_from_search?: from_search?)
    |> rerender(%{state | main_menu?: true})
  end

  # Shut with nothing run and no key passed on (Esc, a press outside): the
  # search box the press on the dots took the keyboard from gets it back,
  # as for a menubar menu (QA B-415).
  defp shut_main_menu(scene) do
    view = scene.assigns.state.view

    if scene.assigns[:main_from_search?] == true and Map.get(view, :dialog) == nil and
         not view.editing?,
       do: send(self(), :refocus_search)

    close_main_menu(scene)
  end

  defp close_main_menu(scene) do
    :ok = release_input(scene)
    send_parent_event(scene, {:menu_closed})
    rerender(scene, shut_zone_list(%{scene.assigns.state | main_menu?: false, main_hover: nil}))
  end

  defp shut_zone_list(state), do: %{state | zone_list?: false, zone_scroll: 0, zone_hover: nil}

  # The zone list's rows, its top-right corner and the room it may take: the
  # window less the band, the status bar and 8 (shell spec §2). Before the
  # bar has heard the room below it, nineteen whole rows.
  @zone_room_unknown 19 * 32
  defp zone_rows(state), do: MainMenu.zone_rows(Map.get(state.todos, :time_zone, :system))
  defp zone_corner(state), do: MainMenu.zone_corner(main_corner(state))

  defp zone_room(%{room_below: room}) when is_number(room) and room > 8, do: room - 8
  defp zone_room(_state), do: @zone_room_unknown

  defp zone_hover(%{main_menu?: true, zone_list?: true} = state, coords),
    do:
      MainMenu.zone_at(
        zone_rows(state),
        zone_corner(state),
        zone_room(state),
        state.zone_scroll,
        coords
      )

  defp zone_hover(_state, _coords), do: nil

  # The segment under the last pointer position, while nothing (a scrim, an
  # open list) stands between the pointer and the band.
  defp resting_seg_hover(%{pointer: nil}), do: nil

  defp resting_seg_hover(%{open_dropdown: nil, pointer: pointer} = state) do
    if Map.get(state.view, :dialog) == nil, do: view_segment_at(state, pointer)
  end

  defp resting_seg_hover(_state), do: nil

  # The wheel is captured with the pointer and dropped by the catch-all: no
  # toolbar list scrolls, and the list pane, which requests the wheel for the
  # whole window, scrolled the rows under the open list (QA B-278).
  #
  # Opened by a press that took the keyboard from the search box, the list
  # remembers it, as a menubar menu does (QA B-415).
  defp open_dropdown(scene, id, from_search? \\ nil) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button, :key, :cursor_scroll])
    state = scene.assigns.state

    from_search? =
      if is_nil(from_search?),
        do: state.view.focus == :search or search_just_blurred?(scene),
        else: from_search?

    scene
    |> assign(list_from_search?: from_search?)
    |> rerender(%{state | open_dropdown: id, hover: nil, seg_hover: nil})
  end

  # Every way a toolbar list closes comes through here, so the root hears it
  # once: the press that opened the list blurred any editor field, the same
  # as a menubar menu (QA B-099, B-100). Shut with nothing chosen (Esc, or a
  # press on its own box or outside it), a list opened from the search box
  # gives the box its keyboard back (QA B-415). A key that shut it goes on
  # to the viewport instead.
  defp close_dropdown(scene, how \\ :closed) do
    :ok = release_input(scene)
    send_parent_event(scene, {:menu_closed})
    state = scene.assigns.state

    if how == :dismissed and scene.assigns[:list_from_search?] == true and
         Map.get(state.view, :dialog) == nil and not state.view.editing?,
       do: send(self(), :refocus_search)

    scene
    |> assign(list_from_search?: false)
    |> rerender(%{state | open_dropdown: nil, hover: nil})
  end

  defp over_search?(%{frame: frame}, {cx, cy}) do
    %{search_x: x, search_width: width} = layout(frame)
    height = Theme.height(:control)
    y = (frame.size.height - height) / 2

    cx >= x and cx <= x + width and cy >= y and cy <= y + height
  end

  defp other_control_at(state, coords) do
    Enum.find(@dropdowns, fn id ->
      id != state.open_dropdown and Dropdown.over_control?(dropdown_opts(state, id), coords)
    end)
  end

  # Choosing a preset writes its query into the bar and lets the bar do the
  # filtering (filter resets to :all) — so the bar is the single source of
  # filtering truth and the dropdown is a menu of queries. Nothing combines
  # invisibly, and every preset teaches its own spelling. The preset list
  # and its results are unchanged; only the mechanism routes through
  # `Core.QueryLang`.
  defp apply_choice(:filter_select, value) do
    query = preset_query(value)
    TodoStore.set_filter(:all)
    TodoStore.set_search(query)
  end

  defp apply_choice(:sort_select, value), do: TodoStore.set_sort(value)

  defp show_view(:list), do: ViewStore.show_list()
  defp show_view(:kanban), do: ViewStore.show_kanban()
  defp show_view(:calendar), do: ViewStore.show_calendar()

  # The box names what is filtering the list. A preset writes its query into
  # the bar and resets the store's filter to :all, and a search runs over
  # everything until it is cleared, so `todos.filter` alone read "All" over
  # a Done list and "Top priority" over a search (QA B-103). With the bar
  # holding a preset's query, that preset; with any other search, All; with
  # the bar empty, the store's filter.
  defp shown_filter(%{search: search, filter: filter}) do
    case String.trim(search) do
      "" -> filter
      query -> Enum.find_value(@filters, :all, fn {_, f} -> preset_query(f) == query && f end)
    end
  end

  defp preset_query(:all), do: ""
  defp preset_query(:active), do: "is:open"
  # "High priority" means open work (the user's ruling, QA Q-019).
  defp preset_query(:high_priority), do: "is:open priority:<=8"
  defp preset_query(:next_30_days), do: "date:<30d"
  defp preset_query(:this_week), do: "date:this_week"
  defp preset_query(:this_month), do: "date:this_month"
  defp preset_query(:overdue), do: "is:overdue"
  defp preset_query(:needs_triage), do: "is:untriaged"
  defp preset_query(:done), do: "status:done"
  defp preset_query(:cancelled), do: "status:cancelled"
  defp preset_query({:top_priority, n}), do: "top:#{n}"
  defp preset_query({:newest, n}), do: "newest:#{n}"
  defp preset_query({:oldest, n}), do: "oldest:#{n}"
  defp preset_query({:random, n}), do: "random:#{n}"
  defp preset_query(_unknown), do: ""

  # ── the menubar ───────────────────────────────────────────────────────────

  # One menu, Settings. The TODO rows and Keyboard shortcuts moved to the
  # one menu behind the three dots, and the View and Help icons went with
  # them (T-97, shell spec §5, §7 item 8). Help has no key of its own: the
  # user ruled that `?` must never open it (QA B-011).
  defp build_menus(todos) do
    [
      %{
        id: :settings,
        icon: "*",
        tooltip: "Settings",
        items:
          [
            %Section{id: "settings_zone_section", label: "Time zone"},
            zone_row(:system, todos.time_zone)
          ] ++
            Enum.map(Clock.zones(), &zone_row(&1, todos.time_zone))
      }
    ]
  end

  # The open one menu is drawn again when a snapshot changes what its rows
  # would do: its heading, a row going grey, Mark done turning into Reopen.
  defp main_stale?(%{main_menu?: true} = state, old_todos, old_view),
    do: MainMenu.model(old_todos, old_view) != MainMenu.model(state.todos, state.view)

  defp main_stale?(_state, _old_todos, _old_view), do: false

  defp zone_row(zone, current) do
    %Toggle{
      id: "tz:#{if zone == :system, do: "system", else: zone}",
      label: Clock.label(zone),
      checked?: zone == current
    }
  end

  # A menu row is a command, run exactly as its key would run it.
  defp menu_action(command, %{todos: todos, view: view}) do
    id = String.to_existing_atom(command)
    context = Keymap.context(view, todos)

    Enum.each(Commands.actions(id, context), fn {module, function, args} ->
      apply(module, function, args)
    end)
  end

  defp sync_menus(scene, %{todos: todos}) do
    Scenic.Scene.put_child(scene, :menu_bar, {:update_menus, build_menus(todos)})
    scene
  end

  # A render hands the IconMenu `state.menus`, the rows as first built (at
  # boot the cursor rows are greyed). When its frame or theme param changed —
  # a resize that moves the menubar, a new room below — Scenic re-inits it
  # from those rows, and Open, Edit, Complete and Delete stayed greyed and
  # dead with a TODO open (QA B-457). So after such a push the live rows are
  # sent again; `{:update_menus, _}` keeps an open menu open.
  defp resync_menus(scene) do
    state = scene.assigns.state
    dress = {state.frame.pin, menu_origin(state.frame), state.room_below}

    if scene.assigns[:menu_dress] == dress do
      scene
    else
      scene |> sync_menus(state) |> assign(menu_dress: dress)
    end
  end

  # The click shield over the open dropdown — see the moduledoc. `bounds`
  # arrive in the widget's own coordinates, which start at its translate.
  defp shield(scene, bounds) do
    state = scene.assigns.state
    {menu_x, menu_y} = menu_origin(state.frame)

    {size, at} =
      case bounds do
        %{x: x, y: y, width: w, height: h} -> {{w, h}, {menu_x + x, menu_y + y}}
        _closed -> {{0, 0}, {menu_x, menu_y}}
      end

    graph =
      Graph.modify(scene.assigns.graph, :menu_shield, fn primitive ->
        primitive
        |> Scenic.Primitive.put(size)
        |> Scenic.Primitive.put_transform(:translate, at)
      end)

    scene |> assign(state: %{state | menu_shield: bounds}, graph: graph) |> push_graph(graph)
  end

  # The second press of a double-click on a row lands where the menu was
  # (QA B-224), so its area is kept for `{:dropdown_closed}` to hold.
  defp remember_menu_pick(%{assigns: %{state: %{menu_shield: %{} = bounds} = state}} = scene) do
    {menu_x, menu_y} = menu_origin(state.frame)
    %{x: x, y: y, width: w, height: h} = bounds
    area = {menu_x + x, menu_y + y, menu_x + x + w, menu_y + y + h}
    assign(scene, state: %{state | menu_pick: area})
  end

  defp remember_menu_pick(scene), do: scene

  # A menu's icon in this bar's coordinates, `{left, top, right, bottom}`.
  defp icon_area(state, menu_id) do
    case Enum.find_index(state.menus, &(&1.id == menu_id)) do
      nil ->
        nil

      index ->
        {menu_x, menu_y} = menu_origin(state.frame)
        left = menu_x + index * @menu_icon
        {left, menu_y, left + @menu_icon, menu_y + @menu_icon}
    end
  end

  defp menu_icon_at(state, {cx, cy}) do
    Enum.find_value(state.menus, fn %{id: id} ->
      case icon_area(state, id) do
        {left, top, right, bottom} when cx >= left and cx < right and cy >= top and cy < bottom ->
          id

        _ ->
          nil
      end
    end)
  end

  # Where the menubar sits in this bar: after the New TODO button.
  defp menu_origin(frame), do: {layout(frame).menu_x, (frame.size.height - @menu_icon) / 2}

  # Every control's x, and the widths a narrow window squeezes, shared by the
  # drawing, the dropdowns' hit-testing and the menubar so they cannot drift
  # apart. Below the natural width (≈1230 px) the search field gives up its
  # width first, then the Filter and Sort boxes share what is still missing;
  # past their floors (≈960 px) the menubar runs off the edge (QA B-043).
  # A changed param re-runs contrib TextField's `init/3`, which starts another
  # caret-blink timer without stopping the last: each resize added one, and
  # the stacked timers hid the caret and never stopped (QA B-340). So the
  # field's width goes in place, which also keeps its typing (QA B-043).
  defp size_search(scene) do
    width = layout(scene.assigns.state.frame).search_width

    if width != Map.get(scene.assigns, :search_width, @search_width) do
      size = {width, Theme.height(:control)}
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: size})
      Scenic.Scene.put_child(scene, :search_field, {:update_settings, %{frame: frame}})
    end

    assign(scene, search_width: width)
  end

  defp segment_id(mode), do: :"view_seg_#{mode}"

  defp segment_width(label),
    do: round(String.length(label) * Theme.font_size(:label) * 0.6) + @segment_pad * 2

  defp switch_width,
    do: Enum.sum(Enum.map(@views, fn {label, _} -> segment_width(label) end)) + @segment_inset * 2

  # Each segment as `{mode, label, x, width}` in the bar's coordinates.
  defp view_segments(at) do
    {segments, _x} =
      Enum.map_reduce(@views, at.view_x + @segment_inset, fn {label, mode}, x ->
        width = segment_width(label)
        {{mode, label, x, width}, x + width}
      end)

    segments
  end

  defp view_segment_at(state, {cx, cy}) do
    height = Theme.height(:control)
    y = (state.frame.size.height - height) / 2

    Enum.find_value(view_segments(layout(state.frame)), fn {mode, _label, x, width} ->
      if cx >= x and cx < x + width and cy >= y and cy <= y + height, do: mode
    end)
  end

  # The track, then one shape per segment carrying its own id and input (a
  # group is never hit-tested), the lit one filled `card`. An off segment
  # under the pointer draws its label `text`, as the lit one does.
  defp draw_view_switch(graph, current, hover, at, y, height) do
    inset = @segment_inset
    seg_h = height - inset * 2
    size = Theme.font_size(:label)

    graph =
      Scenic.Primitives.rrect(graph, {switch_width(), height, Theme.radius()},
        fill: Theme.color(:surface),
        translate: {at.view_x, y}
      )

    Enum.reduce(view_segments(at), graph, fn {mode, label, x, width}, graph ->
      on? = mode == current

      graph
      |> Scenic.Primitives.rrect({width, seg_h, Theme.radius()},
        id: segment_id(mode),
        fill: if(on?, do: Theme.color(:card), else: :clear),
        input: [:cursor_button],
        translate: {x, y + inset}
      )
      |> Scenic.Primitives.text(label,
        font: Theme.font_name(),
        font_size: size,
        fill: Theme.color(if(on? or mode == hover, do: :text, else: :text_muted)),
        text_align: :center,
        translate: {x + width / 2, y + height / 2 + size * 0.36}
      )
    end)
  end

  defp layout(frame) do
    pad = Theme.space(:md)
    gap = Theme.space(:sm)
    clear_width = 32

    natural =
      pad + @search_width + 2 + clear_width + gap * 2 + @dropdown_width + gap +
        @dropdown_width + gap * 2 + switch_width() + gap + @button_width + 20 + gap * 2 +
        @menu_icon * @menu_count + gap + MainMenu.button_size() + pad

    short = max(natural - frame.size.width, 0)
    search_width = max(@search_width - short, @search_min)
    still_short = short - (@search_width - search_width)
    dropdown_width = max(@dropdown_width - div(still_short + 1, 2), @dropdown_min)

    search_x = pad
    clear_x = search_x + search_width + 2
    filter_x = clear_x + clear_width + gap * 2
    sort_x = filter_x + dropdown_width + gap
    view_x = sort_x + dropdown_width + gap * 2
    new_x = view_x + switch_width() + gap

    %{
      search_x: search_x,
      search_width: search_width,
      clear_x: clear_x,
      filter_x: filter_x,
      filter_width: dropdown_width,
      sort_x: sort_x,
      sort_width: dropdown_width,
      view_x: view_x,
      new_x: new_x,
      menu_x: new_x + @button_width + 20 + gap * 2,
      dots_x: new_x + @button_width + 20 + gap * 2 + @menu_icon * @menu_count + gap
    }
  end

  defp menu_theme(room_below) do
    Map.merge(menu_theme(), menu_height(room_below))
  end

  defp menu_theme do
    %{
      background: Theme.color(:bar),
      icon_color: Theme.color(:text_muted),
      icon_hover_color: Theme.color(:text),
      icon_active_color: Theme.color(:text),
      icon_hover_bg: Theme.color(:surface_raised),
      icon_active_bg: Theme.color(:surface),
      dropdown_bg: Theme.color(:panel),
      dropdown_border: Theme.color(:border),
      item_hover_bg: Theme.color(:accent),
      item_text_color: Theme.color(:text),
      item_hover_text_color: Theme.color(:text_inverse),
      font: Theme.font_name(),
      height: @menu_icon,
      icon_button_size: @menu_icon,
      icon_font_size: 18,
      dropdown_width: 240,
      dropdown_item_height: 28,
      dropdown_font_size: Theme.font_size(:small)
    }
  end

  # A menu opens a few pixels above the bar's foot, so `room_below` (the
  # bar's foot to the status bar) leaves it that gap above the status bar.
  defp menu_height(room) when is_number(room) and room > 0, do: %{max_dropdown_height: room}
  defp menu_height(_room), do: %{}

  defp sync_search(scene, new_text),
    do: assign(scene, state: put_search(scene.assigns.state, scene, new_text))

  # Every search the bar starts goes through here, so that its snapshot is
  # known for the bar's own when it comes back, and is not put over what
  # was typed since (QA B-133).
  defp send_search(state, text) do
    TodoStore.set_search(text)
    %{state | echoes: state.echoes ++ [text]}
  end

  defp put_search(state, scene, text) do
    FieldText.put(scene, :search_field, text)
    %{state | puts: state.puts ++ [text]}
  end

  # A cleaned paste goes back with its caret where the paste left it, not
  # at the end (QA B-448).
  defp put_cleaned_search(state, scene, raw) do
    clean = FieldText.put_cleaned(scene, :search_field, raw, &Validate.printable/1)
    %{state | puts: state.puts ++ [clean]}
  end

  defp echo?(echoes, search), do: search in echoes

  # The store applies the field's texts in order, so an echo also accounts
  # for every older text whose snapshot was coalesced away; the field
  # reports its puts in order too.
  defp drop_through(texts, text),
    do: Enum.drop(texts, Enum.find_index(texts, &(&1 == text)) + 1)
end
