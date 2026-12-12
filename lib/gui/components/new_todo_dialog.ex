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

  ## Keyboard

  Tab and Shift+Tab move between the three text fields and the Priority and
  Status lists (QA B-024). A focused list opens on Space, Enter, Down or Up;
  while open, Up and Down move the highlight and Enter or Space picks it.
  The due-date picker is still mouse-only (B-014). The dialog requests
  `:key` while it is open and moves focus itself, because a `TextField`
  knows nothing about its neighbours. The field that had focus may still
  insert the tab character before it hears the blur — the key reaches both
  processes — so every `text_changed` strips a stray tab and writes the
  clean text back. Which field has focus is tracked here (`focused_field`)
  from the fields' own focus events and from the moves this dialog makes.

  ## Labels

  The label vocabulary is offered as a band of bubbles under the tags field,
  only while that field has the keyboard: a wrapping flow that shows a
  dozen-plus labels at a glance, and scrolls with the wheel when there are
  more. Its scroll offset is component-local like every other scroll fact.

  ## Similar TODOs

  While the title is typed, existing TODOs with similar titles
  (`Core.Similar`, done and cancelled ones included) are listed beside the
  panel, level with the title, so they cover none of the form and never take
  the keyboard (QA B-067, INBOX U-005). A click on one parks the draft, as
  any close does, and opens that TODO instead. Esc hides the list until the
  title changes; a second Esc closes the dialog as before. A window too
  narrow for a column beside the panel shows no list.

  ## Make subtask of…

  The field beside Cancel and Create picks the draft's parent (QA Q-025
  piece b): three or more characters list `Core.Subtasks.parent_candidates/4`
  in the similar titles' column, ending level with the field. A press on a
  row, or Enter for the first, sets `draft.parent_uuid` as the details
  pane's "New subtask…" does, and empties the field. Esc empties it first.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias ScenicWidgets.{DatePicker, ModalShell, TextField}
  alias TodoMe.Core.{Links, Similar, Status, Subtasks, Validate}
  alias TodoMe.GUI.NamedComponent
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.{Button, Dropdown, FieldText, TagEditor}
  alias TodoMe.RadixCache.{EditDraftStore, Sources, TodoStore, ViewStore}

  # Tall enough that the priority dropdown, which opens upward, fits inside
  # the panel: 11 rows at `Theme.height(:control)` is 352px, so its anchor
  # cannot sit closer than that to the panel's top edge. The label band
  # between the tags row and the priority row is reserved space, so opening
  # it covers nothing.
  @panel {560, 556}

  # Rows, relative to the panel's top. The label band sits between the tags
  # row and the priority row; the due-date picker hangs below the controls.
  @tags_y 288
  @band_y 326
  @band_h 84
  @controls_y 444

  # A window too short for the panel takes up to this much out of the label
  # band (the controls row and the panel's foot rise with it), so the heading,
  # its "↳ parent ×" and the buttons stay on screen (QA B-025).
  @max_squeeze 28
  @squeeze_margin 8

  # Tab order. The date picker is still a mouse control (QA B-014).
  @text_fields [:title_field, :description_field, :tag_field, :parent_field]

  @unpicked_parent ~s(Pick a parent from the list, or clear "Make subtask of…")
  # Long enough for a pressed field's `focus_gained` to land (QA B-125).
  @keep_typing_ms 120

  # The letter keys: a Ctrl chord on one is carried over the Due calendar.
  @letter_keys for c <- ?a..?z, do: String.to_atom("key_" <> <<c>>)

  # A press on the scrim this soon after opening is a double-click's second.
  @double_click_ms 500
  @selects [:dialog_priority_select, :dialog_status_select]
  # "Make subtask of…" sits under the controls, beside Cancel and Create.
  @tab_order (@text_fields -- [:parent_field]) ++ @selects ++ [:parent_field]

  @modifier_keys ~w(key_leftshift key_rightshift key_leftctrl key_rightctrl key_leftalt key_rightalt)a

  # Chosen-tag chips: the first row sits beside the field, from `@chips_x`,
  # and up to two more wrap under it, pushing the label band down (B-019).
  # The drawing and the maths are `TagEditor`'s (QA B-068).
  @chips_x 178
  @max_chip_rows 3

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000
  # Same ladder as `TodoDetailsPane`, to 89 per DEVIATIONS T14. The hints sit
  # on the two ends so the scale reads without a legend; lower is more urgent.
  @priorities [
    {"No priority", nil},
    {"P1 — now", 1},
    {"P2", 2},
    {"P3", 3},
    {"P5", 5},
    {"P8", 8},
    {"P13", 13},
    {"P21", 21},
    {"P34", 34},
    {"P55", 55},
    {"P89 — someday", 89}
  ]

  # `parent_uuid` is set by the details pane's "New subtask…" (QA Q-025
  # piece a): Create then makes a subtask of it.
  # The `EditDraftStore` key of the dialog's draft (M-676): never a uuid.
  @draft_key "new_todo_dialog"

  @empty_draft %{
    title: "",
    description: "",
    priority: nil,
    status: nil,
    tags: [],
    due_date: nil,
    parent_uuid: nil
  }

  # One fixed id per similar-title row, so ids never grow with the data and
  # a row can be clicked by name (QA B-067).
  @similar_ids [
    :similar_todo_0,
    :similar_todo_1,
    :similar_todo_2,
    :similar_todo_3,
    :similar_todo_4
  ]

  @doc "The `EditDraftStore` key the dialog keeps its draft under (Merlinex M-676)."
  def draft_key, do: @draft_key

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "NewTodoDialog needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    view = Scenic.PubSub.get(Sources.view()) || %{dialog: nil}
    kept = EditDraftStore.get(@draft_key)

    state = %{
      frame: frame,
      # What the dialog held when the app last died, if anything (Merlinex
      # M-676): it is the parked draft the next open shows.
      draft: if(kept, do: kept.draft, else: @empty_draft),
      # What the text fields' params say. Never changed: a changed param
      # re-inits a TextField in place, dropping its focus mid-typing and
      # starting a second blink timer beside the first, so the caret flickers
      # or vanishes (QA B-149). Typed text lives in `draft`; opening puts it
      # in the fields.
      field_seed: @empty_draft,
      error: nil,
      open?: view.dialog == :new_todo,
      open_dropdown: nil,
      hover: nil,
      tag_query: nil,
      tag_text: if(kept, do: kept.tag_text, else: ""),
      tag_scroll: 0,
      tag_highlight: nil,
      focused_field: nil,
      # A Create click refused while this field had focus: the title takes
      # the keyboard once that field's `focus_lost` has blurred it (QA B-115).
      refocus_title_after: nil,
      # The text field a press outside it last blurred: a press on the empty
      # panel gives it the keyboard back (QA B-125).
      blurred_field: nil,
      # Characters typed while no field had the keyboard, with when, and
      # when the Due calendar last closed: the letter that closed it goes to
      # the field the calendar took the keyboard from (Merlinex M-595).
      typed_ahead: [],
      picker_closed_at: nil,
      similar: [],
      similar_hidden?: false,
      # What "Make subtask of…" holds: 3+ characters list the TODOs the
      # draft could hang off in the similar titles' place (QA Q-025 piece b).
      parent_query: if(kept, do: kept.parent_query, else: ""),
      # The `[[query` before the description's caret, with the text it was
      # found in (`Core.Links.open_query/2`): the link picker (QA B-075).
      link_query: nil,
      # The picker row Down/Up lit, which Enter picks; the first at first.
      link_highlight: 0,
      # The uuid of the TODO on that row once Down/Up has lit one, so the
      # row can follow it when another client's write moves it (QA B-390).
      link_lit: nil,
      draft_epoch: Map.get(view, :new_todo_draft_epoch, 0),
      # What this dialog last told the store about `new_todo_unsaved?`.
      reported_unsaved?: false,
      # What this dialog last kept in the `EditDraftStore` (M-676).
      kept: kept,
      # False while a host's own dialog is up over the workspace (Merlinex's
      # Open Memex over this one): its keys are not this dialog's (M-384).
      host_keys?: true
    }

    graph = render(state)

    # A kept draft counts as unsaved at once, so the window's × asks.
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph) |> report_unsaved()
    if state.open?, do: request_input(scene, [:key, :codepoint, :cursor_scroll])
    Scenic.PubSub.subscribe(Sources.view())
    # The similar titles follow the store while open: another client's rename
    # or status change must not leave a stale row (QA B-130).
    Scenic.PubSub.subscribe(Sources.todos())
    {:ok, scene}
  end

  # The dialog is a permanent layer: it is created once and decides for itself
  # whether to draw. Opening it therefore costs no component churn, and
  # pressing Escape immediately after opening cannot kill a half-initialised
  # button — which is exactly what destroying it used to do.
  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    scene =
      scene
      |> adopt_draft_epoch(Map.get(view, :new_todo_draft_epoch, 0))
      |> report_unsaved(Map.get(view, :new_todo_unsaved?, false))

    open? = view.dialog == :new_todo
    was_open? = scene.assigns.state.open?

    cond do
      open? and not was_open? ->
        if scene.assigns.state.open_dropdown != nil, do: release_input(scene)

        # The parked draft (empty after Cancel or Create, QA Q-006), plus
        # whatever the opener asked for — the calendar opens this with the
        # clicked day as the due date.
        parked = scene.assigns.state
        defaults = view |> Map.get(:new_todo_defaults, %{}) |> Map.take(Map.keys(@empty_draft))

        state = %{
          scene.assigns.state
          | open?: true,
            draft: Map.merge(parked.draft, defaults),
            error: nil,
            open_dropdown: nil,
            hover: nil,
            tag_query: nil,
            tag_text: parked.tag_text,
            tag_scroll: 0,
            tag_highlight: nil,
            focused_field: :title_field,
            similar: similar_to(Map.merge(parked.draft, defaults).title),
            similar_hidden?: false,
            link_query: nil,
            # Kept with the draft, as a half-typed tag is (QA B-212), unless
            # the opener names the parent itself ("New subtask…").
            parent_query:
              if(Map.has_key?(defaults, :parent_uuid), do: "", else: parked.parent_query)
        }

        scene = assign(scene, opened_at: System.monotonic_time(:millisecond))
        {:noreply, updated} = rerender(scene, state)
        request_input(updated, [:key, :codepoint, :cursor_scroll])

        # The fields keep their own text across close/open — they are live
        # components now, not re-inited ones — so they are set to the draft
        # explicitly, the documented way. (It used to be cleared by accident:
        # Scenic's `{:_update_, ...}` re-ran TextField's init, which reset the
        # text AND leaked a blink timer per open. Fixing the leak kept the
        # text too.) They keep their scroll as well, so each put also scrolls
        # to its caret: an empty title after a long one hid it (QA B-251).
        FieldText.put(updated, :title_field, state.draft.title)
        FieldText.put(updated, :description_field, state.draft.description)
        FieldText.put(updated, :tag_field, state.tag_text)
        FieldText.put(updated, :parent_field, state.parent_query)
        Scenic.Scene.put_child(updated, :title_field, :focus)
        {:noreply, updated}

      was_open? and not open? ->
        # Closing with a list open (Escape mid-choice) must drop the capture
        # or the dead dialog eats every click in the app.
        if scene.assigns.state.open_dropdown != nil, do: release_input(scene)

        # And the fields must be blurred: a parked TextField that stays
        # focused keeps receiving every keystroke in the app — an enter in
        # some other pane's field submitted this dead dialog's stale draft
        # and created phantom TODOs (found by spex ordering, 2026-08-31).
        Scenic.Scene.put_child(scene, :title_field, :blur)
        Scenic.Scene.put_child(scene, :description_field, :blur)
        Scenic.Scene.put_child(scene, :tag_field, :blur)
        Scenic.Scene.put_child(scene, :parent_field, :blur)
        unrequest_input(scene, [:key, :codepoint, :cursor_scroll])

        rerender(scene, %{
          scene.assigns.state
          | open?: false,
            refocus_title_after: nil,
            blurred_field: nil,
            error: nil,
            open_dropdown: nil,
            hover: nil,
            tag_query: nil,
            tag_scroll: 0,
            tag_highlight: nil,
            focused_field: nil,
            similar: [],
            similar_hidden?: false,
            link_query: nil
        })

      true ->
        {:noreply, scene}
    end
  end

  def handle_info({:end_pick_hold, ref}, scene),
    do: {:noreply, Dropdown.end_pick_hold(scene, ref)}

  # The keyboard goes back to the field the press blurred, if nothing has
  # taken it since (QA B-125). The tag field's suggestions stay shut, as any
  # popup's do after a press outside it; typing opens them again (QA B-201).
  # "Make subtask of…" keeps its list through a blur, so it types again too
  # (QA B-190).
  def handle_info(:keep_typing, scene) do
    case scene.assigns.state do
      %{open?: true, focused_field: nil, blurred_field: id} = state
      when id in [:title_field, :description_field, :tag_field, :parent_field] ->
        Scenic.Scene.put_child(scene, id, :focus)
        replay_closing_input(scene, id, closing_input(state))

        state = %{state | focused_field: id, blurred_field: nil, typed_ahead: [], picker_closed_at: nil}
        {:noreply, elem(rerender(scene, state), 1)}

      state ->
        {:noreply, assign(scene, state: %{state | typed_ahead: [], picker_closed_at: nil})}
    end
  end

  # After a label is picked from the band by mouse (QA B-144): the Tags field
  # types again and the band offers the rest, unless another field or list
  # has taken the keyboard since.
  def handle_info(:keep_tag_typing, scene), do: handle_info({:keep_tag_typing, 0}, scene)

  # `scroll`: where the band's "+N more" pill left it (T-131 A2b).
  def handle_info({:keep_tag_typing, scroll}, scene) do
    case scene.assigns.state do
      %{open?: true, focused_field: field} = state when field in [nil, :tag_field] ->
        Scenic.Scene.put_child(scene, :tag_field, :focus)

        state = %{
          state
          | focused_field: :tag_field,
            # What was typed, so a press on the band's empty space keeps the
            # query; after a pick it is "" (QA B-374).
            tag_query: state.tag_text,
            tag_scroll: scroll,
            tag_highlight: nil
        }

        {:noreply, elem(rerender(scene, state), 1)}

      _state ->
        {:noreply, scene}
    end
  end

  # A store snapshot redraws the similar titles only when their rows changed;
  # Esc's hiding is kept (QA B-130).
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    case scene.assigns.state do
      %{open?: true} = state ->
        similar = Similar.titles(state.draft.title, todos.all, limit: length(@similar_ids))

        # "↳ <parent>" follows a rename or a delete too (QA Q-025 piece a),
        # and an open `[[` column its rows (QA B-390).
        cond do
          live_link_query(state) != nil ->
            rerender(scene, follow_link_lit(%{state | similar: similar}))

          # A press or Enter takes the "subtask of" row at its number from
          # the live store: undrawn, it picked a TODO never shown (QA B-391).
          state.parent_query != "" ->
            rerender(scene, %{state | similar: similar})

          similar == state.similar and is_nil(state.draft.parent_uuid) ->
            {:noreply, scene}

          true ->
            rerender(scene, %{state | similar: similar})
        end

      _closed ->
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

  # A theme switch rebuilds this dialog from nothing (T-177): the parked
  # draft goes to the root first and comes back to the new dialog, so a
  # switch changes colour only (shell spec §4). The fields' undo history
  # does not come with it. A shown dialog can't be under the menu (the ⋯
  # press parks it), so only a parked draft is carried there. A host that
  # takes the workspace off screen with the dialog *shown* (Merlinex's view
  # switch, M-145) adds a dialog that opens at once with empty fields: the
  # fields seeded from `field_seed` while the draft came back out of sight,
  # no field had the keyboard, and Create wrote text the screen did not
  # show. A shown dialog therefore puts the draft in its fields, as opening
  # does, and gives the keyboard back to the field that had it.
  def handle_put(
        {:theme_carry,
         %{draft: draft, tag_text: tag_text, parent_query: parent_query} = carry},
        scene
      ) do
    state = %{scene.assigns.state | draft: draft, tag_text: tag_text, parent_query: parent_query}

    if state.open? do
      field = carried_field(carry)
      {:noreply, updated} = rerender(scene, %{state | focused_field: field})
      FieldText.put(updated, :title_field, draft.title)
      FieldText.put(updated, :description_field, draft.description)
      FieldText.put(updated, :tag_field, tag_text)
      FieldText.put(updated, :parent_field, parent_query)
      Scenic.Scene.put_child(updated, field, :focus)
      {:noreply, updated}
    else
      rerender(scene, state)
    end
  end

  # The workspace's root passes on its host's `keys?`, as it does to the
  # details pane (Merlinex M-142): while the host's dialog is up over this
  # one, an Escape meant for it closed both at once (Merlinex M-384, F-301).
  # The fields read the keyboard themselves, so they are shielded too (the
  # shared field's `overlay_open`), and the focused one keeps its focus for
  # when the host's dialog goes.
  def handle_put({:host_keys, host_keys?}, scene) do
    state = scene.assigns.state

    if host_keys? != state.host_keys? do
      for field <- [:title_field, :description_field, :tag_field, :parent_field],
          do: Scenic.Scene.put_child(scene, field, {:set_overlay_open, not host_keys?})
    end

    # The press that opened the host's menu blurred the field typed in: when
    # the menu (or the dialog it opened) goes, the keyboard goes back to it,
    # as the details pane's does (Merlinex M-388, F-304).
    if host_keys? and not state.host_keys?,
      do: Process.send_after(self(), :keep_typing, @keep_typing_ms)

    {:noreply, assign(scene, state: %{state | host_keys?: host_keys?})}
  end

  # The host's Edit menu (Merlinex M-474, F-380): the press on its header
  # blurred the field typed in (`blurred_field`) until the menu goes, so the
  # action goes to that field, or to the one still focused, as its chord
  # would. A field's own events then update the draft as typing does.
  def handle_put({:field_action, action}, %{assigns: %{state: %{open?: true} = state}} = scene) do
    case state do
      %{focused_field: field} when field in @text_fields ->
        Scenic.Scene.put_child(scene, field, {:action, action})

      %{focused_field: nil, blurred_field: field} when field in @text_fields ->
        Scenic.Scene.put_child(scene, field, {:action, action})

      _state ->
        :ok
    end

    {:noreply, scene}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_call(:theme_carry, _from, scene) do
    %{
      draft: draft,
      tag_text: tag_text,
      parent_query: parent_query,
      focused_field: focused,
      blurred_field: blurred
    } = scene.assigns.state

    {:reply,
     %{
       draft: draft,
       tag_text: tag_text,
       parent_query: parent_query,
       focused_field: focused,
       blurred_field: blurred
     }, scene}
  end

  # The text field that had the keyboard when the dialog was carried, or the
  # one the host's press blurred on the way out (the View menu click that
  # starts a view switch lands outside the dialog); the title, as on
  # opening, when neither (a list was focused).
  defp carried_field(%{focused_field: field}) when field in @text_fields, do: field
  defp carried_field(%{blurred_field: field}) when field in @text_fields, do: field
  defp carried_field(_carry), do: :title_field

  # What was typed from just before the Due calendar closed until now: the
  # key that closed it (a letter's character reaches this dialog a moment
  # before the picker's event does; an editing key, re-sent by the picker,
  # just after) and any typed in the wait after. Input from longer before
  # that, while no field had the keyboard for another reason (a dropdown's
  # press), goes nowhere, as before.
  @typed_ahead_window_ms 250
  defp closing_input(%{picker_closed_at: nil}), do: []

  defp closing_input(%{picker_closed_at: closed_at, typed_ahead: typed}) do
    for {input, at} <- typed, at >= closed_at - @typed_ahead_window_ms, do: input
  end

  # The kept input goes back through the viewport in the order it was typed,
  # so a Backspace deletes and Home moves the caret in the field, and Enter
  # reaches this dialog with a field focused, as if the calendar had not
  # been there (Merlinex M-599, F-495). The field must hold the `:codepoint`
  # capture first: it takes it while handling `:focus`, so wait until it has
  # handled that before sending.
  # Kept for a second: long enough for the calendar's close and the wait
  # after it, never long enough to replay typing from before the press.
  defp type_ahead(state, input) do
    now = System.monotonic_time(:millisecond)
    kept = for {_input, at} = typed <- state.typed_ahead, at >= now - 1000, do: typed
    %{state | typed_ahead: kept ++ [{input, now}]}
  end

  defp replay_closing_input(_scene, _id, []), do: :ok

  defp replay_closing_input(scene, id, inputs) do
    {:ok, [field]} = Scenic.Scene.child(scene, id)
    _ = :sys.get_state(field)
    Enum.each(inputs, &Scenic.ViewPort.Input.send(scene.viewport, &1))
  end

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── field events ──────────────────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event(event, from, scene) do
    case do_handle_event(event, from, scene) do
      {:cont, event, scene} -> {:cont, event, report_unsaved(scene)}
      {reply, scene} -> {reply, report_unsaved(scene)}
    end
  end

  defp do_handle_event({:text_changed, :title_field, text}, _from, scene) do
    # Only the draft changes, and the similar-titles column when its rows do;
    # the field the user is typing into is never touched (`field_seed`
    # never changes).
    before = scene.assigns.state.draft.title
    scene = put_draft(scene, :title, one_line(scene, :title_field, text))
    state = scene.assigns.state
    similar = similar_to(state.draft.title)

    # An echo of the same text (a programmatic write) keeps Esc's hiding.
    if state.draft.title == before or
         (similar == state.similar and not state.similar_hidden?) do
      {:halt, scene}
    else
      {:noreply, updated} = rerender(scene, %{state | similar: similar, similar_hidden?: false})
      {:halt, updated}
    end
  end

  # A cut reports only the text it took: keep what the field kept (QA B-114).
  defp do_handle_event({:clipboard_cut, id, _cut}, from, scene)
       when id in @text_fields do
    case FieldText.of(scene, id) do
      nil -> {:halt, scene}
      text -> do_handle_event({:text_changed, id, text}, from, scene)
    end
  end

  # A `[[` before the caret lists the TODOs it could link to in the similar
  # titles' place, as the details editor does (QA B-075). Enter with one
  # offered picks the lit row (the first, until Down moves it): the field
  # reports it as a newline at the caret, which the pick replaces.
  defp do_handle_event({:text_changed, :description_field, text}, _from, scene) do
    text = untabbed(scene, :description_field, text)

    case enter_on_link(scene.assigns.state, text) do
      {found, choice} ->
        {:halt, pick_link(scene, found, choice)}

      nil ->
        scene = put_draft(scene, :description, text)
        state = scene.assigns.state

        link_query =
          case Links.open_query(text, FieldText.caret(scene, :description_field)) do
            nil -> nil
            found -> Map.put(found, :text, text)
          end

        if link_query == state.link_query,
          do: {:halt, scene},
          else:
            {:halt,
             elem(
               rerender(scene, %{state | link_query: link_query, link_highlight: 0, link_lit: nil}),
               1
             )}
    end
  end

  defp do_handle_event({:text_changed, :tag_field, text}, _from, scene) do
    text = one_line(scene, :tag_field, text)
    # What the field holds, whatever its focus: Create keeps it (QA B-018).
    state = %{scene.assigns.state | tag_text: text}

    # Only a field that has the keyboard narrows the band. The field is also
    # written to programmatically — cleared on open, cleared after a tag is
    # added — and each write echoes a `text_changed`, which used to pop the
    # whole vocabulary up under a dialog nobody had touched yet.
    if state.focused_field == :tag_field do
      state = %{state | tag_query: text, tag_scroll: 0, tag_highlight: nil}
      {:noreply, updated} = rerender(scene, state)
      {:halt, updated}
    else
      {:halt, assign(scene, state: state)}
    end
  end

  # Only typing redraws: the write that empties the field on open or after
  # a pick echoes a `text_changed` too.
  defp do_handle_event({:text_changed, :parent_field, text}, _from, scene) do
    text = one_line(scene, :parent_field, text)
    state = scene.assigns.state

    cond do
      text == state.parent_query -> {:halt, scene}
      state.focused_field == :parent_field -> {:halt, rerender_parent_query(scene, text)}
      true -> {:halt, assign(scene, state: %{state | parent_query: text})}
    end
  end

  # Enter takes the first candidate, as a press on it would.
  defp do_handle_event({:enter_pressed, :parent_field, _text}, _from, scene) do
    case parent_choices(scene.assigns.state) do
      [first | _rest] -> {:halt, pick_parent(scene, first)}
      [] -> {:halt, scene}
    end
  end

  defp do_handle_event({:focus_gained, :tag_field}, _from, scene) do
    # The capture follows the focus; see the `@text_fields` clauses below.
    Scenic.Scene.put_child(scene, :tag_field, :focus)

    # Clicking into the empty field shows the whole vocabulary — the
    # TiddlyWiki gesture the interface is copied from. Into one still
    # holding a half-typed label, the labels that match it (QA B-146).
    state = %{
      scene.assigns.state
      | focused_field: :tag_field,
        tag_query: scene.assigns.state.tag_text,
        tag_scroll: 0,
        tag_highlight: nil
    }

    {:noreply, updated} = rerender(scene, state)
    {:halt, updated}
  end

  # The scroll is kept while the band is shut (every route that opens it
  # again sets its own): a press on the band's "+N more" pill blurs Tags
  # first, and it scrolls on from there (T-131 A2b).
  defp do_handle_event({:focus_lost, :tag_field}, _from, scene) do
    Scenic.Scene.put_child(scene, :tag_field, :blur)
    state = release_focus(scene.assigns.state, :tag_field)

    state = %{
      state
      | blurred_field: :tag_field,
        tag_query: nil,
        tag_highlight: nil
    }

    {:noreply, updated} = rerender(scene, state)
    {:halt, updated}
  end

  # A field taking the keyboard from a focused list redraws, so the list
  # drops its focus border.
  defp do_handle_event({:focus_gained, id}, _from, scene) when id in @text_fields do
    # A click focuses a field without its taking the `:codepoint` capture,
    # and blurs one without releasing it: a stale capture then swallows all
    # typing (QA B-069). `:focus` and `:blur` keep the capture with the focus.
    Scenic.Scene.put_child(scene, id, :focus)

    state = %{
      scene.assigns.state
      | focused_field: id,
        refocus_title_after: nil,
        blurred_field: nil
    }

    {:noreply, updated} = rerender(scene, state)
    {:halt, updated}
  end

  defp do_handle_event({:focus_lost, id}, _from, scene) when id in @text_fields do
    Scenic.Scene.put_child(scene, id, :blur)
    state = %{release_focus(scene.assigns.state, id) | blurred_field: id}

    if state.refocus_title_after == id,
      do: {:halt, focus_title(scene, %{state | refocus_title_after: nil})},
      else: {:halt, assign(scene, state: state)}
  end

  defp do_handle_event({:enter_pressed, :tag_field, text}, _from, scene) do
    # Enter adds the label highlighted with Down/Up if there is one (QA
    # B-020), otherwise whatever is typed — an existing tag or a brand-new one.
    state = scene.assigns.state
    highlighted = TagEditor.highlighted(state, state.draft.tags)
    {:halt, add_tag(scene, highlighted || text)}
  end

  defp do_handle_event({:enter_pressed, :title_field, _text}, _from, scene) do
    {:halt, submit(scene)}
  end

  # The press that opened the calendar blurred the field typed in, and the
  # open calendar held the keyboard: once it has closed, by any route, that
  # field gets the keyboard back, as after any other press in the panel (QA
  # B-125). It said nothing on Esc or a press outside, so every letter after
  # it was dropped until a field was pressed (T-136, QA F-039).
  # A key closes the calendar and is passed on as if it had not been there
  # (the picker's doc), but the character it types comes separately and
  # found no field with the keyboard: it waits in `typed_ahead` until the
  # field has it back (Merlinex M-595, F-491).
  defp do_handle_event({:date_picker_closed, :dialog_due_date}, _from, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    state = %{scene.assigns.state | picker_closed_at: System.monotonic_time(:millisecond)}
    {:halt, assign(scene, state: state)}
  end

  defp do_handle_event({:date_selected, :dialog_due_date, date}, _from, scene) do
    {:noreply, updated} = rerender(scene, put_in_draft(scene, :due_date, date))
    {:halt, updated}
  end

  defp do_handle_event({:date_cleared, :dialog_due_date}, _from, scene) do
    {:noreply, updated} = rerender(scene, put_in_draft(scene, :due_date, nil))
    {:halt, updated}
  end

  # A focused field's Esc arrives twice: as this event and as the raw key
  # the dialog requested. The raw key is the one handled (below), as it also
  # comes when a list has the focus.
  defp do_handle_event({:escape_pressed, _id}, _from, scene), do: {:halt, scene}

  defp do_handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}

  # The root says it on the status line (QA B-119).
  defp do_handle_event({:clipboard_error, _op, _reason} = event, _from, scene),
    do: {:cont, event, scene}

  defp do_handle_event(_event, _from, scene), do: {:halt, scene}

  # ── input ─────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # Clicking the dim outside the panel cancels, which is what every modal in
  # every application does. The panel itself swallows clicks so that a stray
  # click inside the dialog does not close it.
  # The two selects are primitives this dialog drew, so they arrive as input on
  # an id. The dropdown scrim is matched before the dialog's own scrim, and
  # closes only the list — a click outside an open menu should dismiss the
  # menu, not the whole dialog underneath it.
  # Just after a pick every press arrives captured: see `Dropdown.hold_after_pick/2`.
  def handle_input(
        {:cursor_button, press},
        _context,
        %{assigns: %{pick_hold: {_, _}, state: %{open_dropdown: nil}}} = scene
      ),
      do: {:noreply, Dropdown.held_press(scene, press)}

  # Create and Cancel close the dialog under the pointer, so the rest of a
  # double-click is held: its second press opened the list row the panel
  # had covered (QA B-333).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :create_todo, scene) do
    {:noreply, scene |> submit(:click) |> Dropdown.hold_after_pick(coords)}
  end

  # Ctrl+Enter creates from whichever field or list has the keyboard: Enter
  # in the title was the only key that did, and nothing said so (QA B-147).
  # Any other modified Enter goes on as a plain one, which is all the
  # clauses below ever matched it as.
  def handle_input(
        {:key, {key, 1, mods}},
        context,
        %{assigns: %{state: %{open?: true}}} = scene
      )
      when key in [:key_enter, :key_kpenter] and is_list(mods) and mods != [] do
    if :ctrl in mods,
      do: {:noreply, create_by_shortcut(scene)},
      else: handle_input({:key, {key, 1, []}}, context, scene)
  end

  # While a list is open the keyboard is captured with the pointer. Up and
  # Down move the highlight, press and repeat (QA B-024).
  def handle_input(
        {:key, {key, action, _mods}},
        _context,
        %{assigns: %{state: %{open_dropdown: open} = state}} = scene
      )
      when not is_nil(open) and key in [:key_down, :key_up] and action in [1, 2] do
    hover =
      Dropdown.step(
        dropdown_opts(state, open),
        state.hover,
        if(key == :key_down, do: 1, else: -1)
      )

    {:noreply, elem(rerender(scene, %{state | hover: hover}), 1)}
  end

  # Enter or Space takes the highlighted option; with none, it just closes.
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open_dropdown: open} = state}} = scene
      )
      when not is_nil(open) and key in [:key_enter, :key_kpenter, :key_space] do
    case state.hover do
      nil -> {:noreply, close_dropdown(scene, state)}
      index -> {:noreply, pick(scene, state, open, index)}
    end
  end

  # A key already on its way when the host's dialog took the keyboard.
  def handle_input({:key, _key_input}, _context, %{assigns: %{state: %{host_keys?: false}}} = scene),
    do: {:noreply, scene}

  # A character reaches the dialog only when no field holds the keyboard. If
  # a press took it from a field that will get it back, the character is
  # kept for `:keep_typing` (above), which gives it to that field when the
  # Due calendar is what closed (Merlinex M-595, F-491).
  def handle_input(
        {:codepoint, {text, mods}},
        _context,
        %{assigns: %{state: %{open?: true, host_keys?: true, focused_field: nil, blurred_field: id} = state}} =
          scene
      )
      when id in @text_fields and is_binary(text) do
    {:noreply, assign(scene, state: type_ahead(state, {:codepoint, {text, mods}}))}
  end

  def handle_input({:codepoint, _input}, _context, scene), do: {:noreply, scene}

  # An editing key in the same gap is kept the same way: the Due calendar
  # re-sends the key that closed it, and no field has the keyboard yet
  # (Merlinex M-599, F-495). Only these: a letter key's character is kept
  # above, and Tab and Esc keep their own meaning here.
  @carried_keys ~w(key_backspace key_delete key_home key_end key_left key_right key_up key_down key_enter key_kpenter)a
  def handle_input(
        {:key, {key, action, _mods}} = input,
        _context,
        %{assigns: %{state: %{open?: true, host_keys?: true, focused_field: nil, blurred_field: id} = state}} =
          scene
      )
      when id in @text_fields and key in @carried_keys and action in [1, 2] do
    {:noreply, assign(scene, state: type_ahead(state, input))}
  end

  # A Ctrl chord on a letter (select all, cut, paste, undo) has no character,
  # so its key is kept the same way (Merlinex M-620, F-516). A plain letter's
  # key goes nowhere here, as before: its character is what is kept. With a
  # list open, the key closes the list (below) instead.
  def handle_input(
        {:key, {key, action, mods}} = input,
        _context,
        %{
          assigns: %{
            state:
              %{open?: true, host_keys?: true, open_dropdown: nil, focused_field: nil, blurred_field: id} = state
          }
        } = scene
      )
      when id in @text_fields and key in @letter_keys and action in [1, 2] do
    if :ctrl in List.wrap(mods),
      do: {:noreply, assign(scene, state: type_ahead(state, input))},
      else: {:noreply, scene}
  end

  # Esc closes the list and does nothing else; it used to reach the root as
  # Back and close the dialog, draft and all (B-012). Any other key closes
  # the list and goes back to the viewport to route as usual, so Tab still
  # walks the fields. Above the Tab clause, which would otherwise take it.
  def handle_input(
        {:key, {key, 1, _mods} = key_input},
        _context,
        %{assigns: %{state: %{open_dropdown: open} = state}} = scene
      )
      when not is_nil(open) and key not in @modifier_keys do
    scene = close_dropdown(scene, state)
    if key != :key_esc, do: Scenic.ViewPort.Input.send(scene.viewport, {:key, key_input})
    {:noreply, scene}
  end

  # Tab and Shift+Tab walk the text fields. Only the press: a held Tab
  # repeats, and a repeat that walked on would skip the field it landed in.
  def handle_input(
        {:key, {:key_tab, 1, mods}},
        _context,
        %{assigns: %{state: %{open?: true}}} = scene
      ) do
    direction = if :shift in List.wrap(mods), do: -1, else: 1
    {:noreply, move_focus(scene, direction)}
  end

  # A focused list opens from the keyboard with the current value
  # highlighted, so Down moves on from it (QA B-024).
  def handle_input(
        {:key, {key, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, open_dropdown: nil, focused_field: id} = state}} =
          scene
      )
      when id in @selects and key in [:key_space, :key_enter, :key_kpenter, :key_down, :key_up] do
    hover = Dropdown.selected_index(dropdown_opts(state, id))
    {:noreply, open_dropdown(scene, id, hover)}
  end

  # Down and Up walk the `[[` picker's rows while the column shows some, and
  # Enter then picks the lit one (QA B-075). The description hears the same
  # key and moves its caret, which is put back at the end of the `[[query`.
  def handle_input(
        {:key, {key, action, mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused_field: :description_field} = state}} = scene
      )
      when key in [:key_down, :key_up] and action in [1, 2] do
    with false <- Enum.any?([:shift, :ctrl, :alt], &(&1 in List.wrap(mods))),
         %{to: caret} <- live_link_query(state),
         {_x, _width} <-
           similar_place(state.frame, ModalShell.bounds(state.frame, panel(state.frame))),
         [_ | _] = links <- link_choices(state) do
      step = if key == :key_down, do: 1, else: -1
      last = length(links) - 1
      highlight = (min(state.link_highlight, last) + step) |> max(0) |> min(last)

      scene =
        if highlight == state.link_highlight,
          do: scene,
          else:
            elem(
              rerender(scene, %{
                state
                | link_highlight: highlight,
                  link_lit: Enum.at(links, highlight).uuid
              }),
              1
            )

      Scenic.Scene.put_child(scene, :description_field, {:action, {:set_cursor, caret}})
      {:noreply, scene}
    else
      _no -> {:noreply, scene}
    end
  end

  # Down and Up walk a highlight through the label band while the tag field
  # has the keyboard, and Enter then takes the highlighted label: without
  # them the band was mouse-only and Enter added the half-typed fragment as
  # a near-duplicate (QA B-020). Up from the first label returns to the
  # typed text. Press and repeat, like any list.
  def handle_input(
        {:key, {key, action, _mods}},
        _context,
        %{assigns: %{state: %{open?: true, focused_field: :tag_field} = state}} = scene
      )
      when key in [:key_down, :key_up] and action in [1, 2] do
    {:noreply, move_highlight(scene, state, if(key == :key_down, do: 1, else: -1))}
  end

  # Esc unwinds the dialog itself; the root's Back leaves it alone. With
  # labels under the Tags field or similar titles showing it hides only
  # them, as it closes only an open list (U-003, QA B-139); the next Esc
  # closes the dialog, parking the draft.
  def handle_input(
        {:key, {:key_esc, 1, _mods}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      ) do
    cond do
      # Typing opens it again, as the details editor's does.
      live_link_query(state) != nil ->
        {:noreply, elem(rerender(scene, %{state | link_query: nil}), 1)}

      TagEditor.suggestions(state, state.draft.tags) != [] ->
        state = %{state | tag_query: nil, tag_scroll: 0, tag_highlight: nil}
        {:noreply, elem(rerender(scene, state), 1)}

      # Whatever the field holds, listed or not (QA B-189).
      state.parent_query != "" ->
        clear_field(scene, :parent_field)
        {:noreply, rerender_parent_query(scene, "")}

      match?(%{similar: [_ | _], similar_hidden?: false}, state) ->
        {:noreply, elem(rerender(scene, %{state | similar_hidden?: true}), 1)}

      true ->
        ViewStore.close_dialog()
        {:noreply, scene}
    end
  end

  def handle_input({:key, _key}, _context, scene), do: {:noreply, scene}

  # The wheel over the label band scrolls it. Requested input arrives for the
  # whole window, so the band's own geometry decides.
  def handle_input(
        {:cursor_scroll, {{_dx, dy}, coords}},
        _context,
        %{assigns: %{state: %{open?: true} = state}} = scene
      ) do
    case TagEditor.band_scroll(
           state,
           state.draft.tags,
           tag_geometry(state.frame),
           tag_origin(state),
           coords,
           dy
         ) do
      nil -> {:noreply, scene}
      offset -> {:noreply, elem(rerender(scene, %{state | tag_scroll: offset}), 1)}
    end
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :cancel_todo, scene) do
    ViewStore.close_dialog()
    {:noreply, scene |> discard_draft() |> Dropdown.hold_after_pick(coords)}
  end

  # A similar title: the draft is parked, as by any close but Cancel, and
  # the existing TODO opens instead (QA B-067), in the list too: a search or
  # filter that hides it gives way, and the status line says so.
  # A link or parent pick closes the rows under the pointer, so the rest of
  # a double-click is held: its second press closed the dialog on the scrim
  # (QA B-330). A similar title's pane opens there too (QA B-331).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, id, scene)
      when id in @similar_ids do
    index = Enum.find_index(@similar_ids, &(&1 == id))
    choices = parent_choices(scene.assigns.state)
    links = link_choices(scene.assigns.state)

    case Enum.at(scene.assigns.state.similar, index) do
      # The press blurred the description, which gets the keyboard back.
      _similar when links != [] ->
        case Enum.at(links, index) do
          nil ->
            {:noreply, scene}

          choice ->
            Process.send_after(self(), :keep_typing, @keep_typing_ms)

            {:noreply,
             scene
             |> pick_link(live_link_query(scene.assigns.state), choice)
             |> Dropdown.hold_after_pick(coords)}
        end

      _similar when choices != [] ->
        case Enum.at(choices, index) do
          nil ->
            {:noreply, scene}

          # The press blurred the field typed in, which gets the keyboard
          # back once that has landed, as after Enter (QA B-190).
          parent ->
            Process.send_after(self(), :keep_typing, @keep_typing_ms)
            {:noreply, scene |> pick_parent(parent) |> Dropdown.hold_after_pick(coords)}
        end

      nil ->
        {:noreply, scene}

      # A switch the pane's unsaved text refuses moves nothing: the search,
      # filter and highlight stay, and the store's refusal is the status
      # line (QA B-221).
      todo ->
        refused? = ViewStore.switch_refused?(todo.uuid)
        ViewStore.close_dialog()
        unless refused?, do: TodoStore.reveal(todo.uuid)
        ViewStore.open_details(todo.uuid)

        if not refused? and hidden?(todo.uuid),
          do: ViewStore.show_status(~s(Opened "#{todo.title}": the list was hiding it))

        # Its pane opens under the pointer: a second press opened the
        # Planned picker there (QA B-331).
        {:noreply, Dropdown.hold_after_pick(scene, coords)}
    end
  end

  # A press on the column that misses every row picks nothing, and the
  # field it blurred gets the keyboard back (QA B-198).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :similar_box, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  # The press is outside the Tags field, which blurs it: once that blur has
  # landed the field gets the keyboard back, as after Enter (QA B-144).
  # The pick empties the field, so the band redraws every other label from
  # its first row: a double-click's second press added the one that slid
  # under the pointer (QA B-335). Held there for the rest of the double-click.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        {:tag_suggestion, tag},
        scene
      ) do
    Process.send_after(self(), :keep_tag_typing, @keep_typing_ms)
    {:noreply, scene |> add_tag(tag) |> Dropdown.hold_after_pick(coords)}
  end

  # "+ new tag …" names no label in its id (`TagEditor`, QA F-035): the
  # label is the typed text as the press finds it, added as a picked one.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}} = press, :tag_new, scene) do
    state = scene.assigns.state

    with %{tags: tags} <- state.draft,
         label when is_binary(label) <- TagEditor.new_label(state, tags) do
      handle_input(press, {:tag_suggestion, label}, scene)
    else
      _no_new_label -> {:noreply, scene}
    end
  end

  # The × after "↳ <parent>": a top-level TODO after all. The press blurred
  # the field typed in, which gets the keyboard back (QA B-125).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :dialog_parent_clear, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    {:noreply, elem(rerender(scene, put_in_draft(scene, :parent_uuid, nil)), 1)}
  end

  # The press blurred the field typed in, which gets the keyboard back
  # (QA B-202). The chips after it slide left, so a double-click's second
  # press removed the next label too (QA B-324): the pointer is held there
  # for the rest of the double-click.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:tag_remove, tag}, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    state = scene.assigns.state
    draft = %{state.draft | tags: TagEditor.remove(state.draft.tags, tag)}
    {:noreply, updated} = rerender(scene, %{state | draft: draft})
    {:noreply, Dropdown.hold_after_pick(updated, coords)}
  end

  # Captured-input dropdowns, exactly as in `ToolsBar` — see `Dropdown`'s
  # moduledoc for the model.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in [:dialog_priority_select, :dialog_status_select] do
    {:noreply, open_dropdown(scene, id)}
  end

  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = scene.assigns.state
    opts = dropdown_opts(state, open)
    other = other_control_at(state, coords)

    cond do
      index = Dropdown.option_at(opts, coords) ->
        {:noreply, scene |> pick(state, open, index) |> Dropdown.hold_after_pick(coords)}

      Dropdown.over_control?(opts, coords) ->
        {:noreply, close_dropdown(scene, state)}

      other != nil ->
        {:noreply, scene |> close_dropdown(state) |> open_dropdown(other)}

      true ->
        {:noreply, close_dropdown(scene, state)}
    end
  end

  def handle_input(
        {:cursor_pos, coords},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = scene.assigns.state
    hover = Dropdown.option_at(dropdown_opts(state, open), coords)

    if hover == state.hover do
      {:noreply, scene}
    else
      {:noreply, elem(rerender(scene, %{state | hover: hover}), 1)}
    end
  end

  # On the **press**, not the release. `AGENTS.md` says the press is the event
  # delivered to the primitive under the cursor, and mixing the two conventions
  # is what made the New TODO button look broken: the tools bar opened this
  # dialog on the press, the scrim unparked under the cursor, and the release
  # of that very same click landed on the scrim and closed it again. The
  # dialog opened and shut inside one click, so the button "did nothing" — by
  # mouse only, which is why pressing `n` always worked and no spex that used
  # the keyboard could see it.
  # The scrim covers the whole frame INCLUDING under the panel, and
  # `ModalShell.panel/4` puts no `input:` on the panel — so without the guard
  # below, a click on the panel body reached the scrim and closed the dialog.
  # Found by hand-QA 2026-08-30: clicking the description box made "everything
  # go away". The description field still *received* that click — TextField
  # requests `:cursor_button` non-positionally and filters by
  # `point_inside?` — which is why typing into it worked right up until the
  # dialog vanished underneath it.
  # Inside the panel, a press that no control or field took is a press on the
  # empty panel, which is not a request to stop typing (QA B-125). Whether a
  # field took it is only known once its `focus_gained` has landed.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :dialog_scrim, scene) do
    # The opening double-click's second press blurred the title the dialog
    # opened in, just as a press on the empty panel does: give it back.
    if inside_panel?(scene.assigns.state, coords) or opening_press?(scene),
      do: Process.send_after(self(), :keep_typing, @keep_typing_ms),
      else: ViewStore.close_dialog()

    {:noreply, scene}
  end

  # The band's empty space is part of the band, not a request to stop
  # typing: Tags gets the keyboard and the band back (QA B-374).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :tag_band, scene) do
    Process.send_after(self(), :keep_tag_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  # The band's own "+N more" / "↑ top" pill scrolls it, by whole rows, to
  # its end and back (T-131 A2b). The press blurs Tags, which closes the
  # band (its scroll kept), so the band opens again where the pill took it.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :tag_band_more, scene) do
    state = scene.assigns.state
    shown = %{state | tag_query: state.tag_text}

    case TagEditor.more_press(shown, state.draft.tags, tag_geometry(state.frame)) do
      nil ->
        Process.send_after(self(), :keep_tag_typing, @keep_typing_ms)
        {:noreply, scene}

      scroll ->
        Process.send_after(self(), {:keep_tag_typing, scroll}, @keep_typing_ms)
        {:noreply, elem(rerender(scene, %{state | tag_scroll: scroll}), 1)}
    end
  end

  # "+N more" is part of the panel, as in the details editor (QA B-218): its
  # press blurred Tags and nothing gave it back, so the next label vanished
  # (QA B-373).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :tag_more, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  def handle_input({:cursor_button, _button}, :dialog_panel, scene), do: {:noreply, scene}
  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # The second press of the double-click that opened the dialog lands on the
  # scrim that has just unparked under the cursor; it is not a request to
  # close (QA B-154). Stamped when the dialog opens.
  defp opening_press?(%{assigns: %{opened_at: at}}),
    do: System.monotonic_time(:millisecond) - at < @double_click_ms

  defp opening_press?(_scene), do: false

  # Opening a list gives it the keyboard too, by mouse as well, so Tab
  # carries on from the list the user last used. The click also blurs the
  # text field that had focus, and that field's `focus_lost` may land after
  # this; `release_focus/2` only clears its own id, so it leaves this alone.
  defp open_dropdown(scene, id, hover \\ nil) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button, :key])
    state = %{scene.assigns.state | open_dropdown: id, hover: hover, focused_field: id}
    {:noreply, updated} = rerender(scene, state)
    updated
  end

  defp pick(scene, state, open, index) do
    items = Keyword.fetch!(dropdown_opts(state, open), :items)
    key = if open == :dialog_priority_select, do: :priority, else: :status
    draft = Map.put(state.draft, key, Dropdown.value_at(items, index))
    close_dropdown(scene, %{state | draft: draft})
  end

  defp close_dropdown(scene, state) do
    :ok = release_input(scene)
    {:noreply, updated} = rerender(scene, %{state | open_dropdown: nil, hover: nil})
    updated
  end

  defp other_control_at(state, coords) do
    Enum.find([:dialog_priority_select, :dialog_status_select], fn id ->
      id != state.open_dropdown and Dropdown.over_control?(dropdown_opts(state, id), coords)
    end)
  end

  defp move_focus(scene, direction) do
    state = scene.assigns.state
    current = state.focused_field || :title_field
    index = Enum.find_index(@tab_order, &(&1 == current)) || 0
    count = length(@tab_order)
    next = Enum.at(@tab_order, rem(index + direction + count, count))

    # The lists are this dialog's own primitives, not children: focus on one
    # is only `focused_field` and the border it draws.
    if current in @text_fields, do: Scenic.Scene.put_child(scene, current, :blur)
    if next in @text_fields, do: Scenic.Scene.put_child(scene, next, :focus)

    # `put_child` focus and blur emit no events, so the bookkeeping the
    # events would have done happens here.
    tag_query = if next == :tag_field, do: state.tag_text, else: nil

    state = %{
      state
      | focused_field: next,
        blurred_field: nil,
        tag_query: tag_query,
        tag_scroll: 0,
        tag_highlight: nil
    }

    elem(rerender(scene, state), 1)
  end

  defp release_focus(%{focused_field: id} = state, id), do: %{state | focused_field: nil}
  defp release_focus(state, _other), do: state

  # Down with the band hidden by Esc shows it again on what is typed
  # (QA B-145).
  defp move_highlight(scene, state, step) do
    shown =
      if step > 0 and state.tag_query == nil,
        do: %{state | tag_query: state.tag_text, tag_scroll: 0, tag_highlight: nil},
        else: state

    moved = TagEditor.move_highlight(shown, shown.draft.tags, tag_geometry(shown.frame), step)
    if moved == state, do: scene, else: elem(rerender(scene, moved), 1)
  end

  # A lone tab added to what the field held is a Tab the field heard before
  # it was blurred: take it back out. Any other tab came in a paste and
  # separates words, so it becomes a space; deleting it glued them
  # together (QA B-148). Other control characters go, and any line break
  # is a newline (QA B-443). Either way the clean text is written back, the
  # caret where the paste left it (QA B-448).
  defp untabbed(scene, id, text),
    do: FieldText.put_cleaned(scene, id, text, cleaner(scene, id, text))

  defp cleaner(scene, id, text) do
    typed? = String.replace(text, "\t", "", global: false) == field_text(scene, id)
    tab = if typed?, do: "", else: " "
    &(&1 |> String.replace("\t", tab) |> Validate.printable())
  end

  # Pasted lines become one in a one-line field: kept, the field drew them
  # over each other until Create joined them (QA B-257, as B-254). Put with
  # its caret scrolled into view (B-253), where the paste left it (B-448).
  defp one_line(scene, id, text) do
    clean = cleaner(scene, id, text)
    FieldText.put_cleaned(scene, id, text, &(&1 |> clean.() |> Validate.one_line()))
  end

  defp field_text(scene, :title_field), do: scene.assigns.state.draft.title
  defp field_text(scene, :description_field), do: scene.assigns.state.draft.description
  defp field_text(scene, :tag_field), do: scene.assigns.state.tag_text
  defp field_text(scene, :parent_field), do: scene.assigns.state.parent_query

  defp inside_panel?(%{frame: frame, open?: open?}, {x, y}) do
    open? and
      (
        b = ModalShell.bounds(frame, panel(frame))

        in_panel =
          x >= b.x and x <= b.x + b.width and y >= b.y and y <= b.y + b.height

        # The due-date calendar hangs below the panel's bottom edge (240x300
        # from just under its control), and the picker takes its clicks via a
        # global input request the scrim cannot see — so without this carve
        # out, choosing a day in the lower weeks dismissed the whole dialog.
        # When the calendar is closed a click here lands on the scrim just
        # under the Due control and is simply ignored, which nobody notices.
        px = b.x + Theme.space(:lg) + 360

        in_picker_zone =
          x >= px and x <= px + 240 and y >= b.y + controls_y(frame) and
            y <= b.y + controls_y(frame) + 34 + 300

        in_panel or in_picker_zone
      )
  end

  # ── submit ────────────────────────────────────────────────────────────────

  # Every other way out (Esc, a click outside, a view switch) parks the
  # draft for the next open; only Cancel and Create throw it away (QA Q-006).
  #
  # The fields answer Ctrl+Z themselves (`undo_keys: true`), and they outlive
  # a draft, so a thrown-away draft takes their history with it: otherwise
  # Ctrl+Z in the next draft brought back the last TODO's title (T-75, old
  # B-160). A parked draft keeps its history; it is the same draft.
  defp discard_draft(scene) do
    Enum.each(@text_fields, &Scenic.Scene.put_child(scene, &1, {:action, :clear_history}))

    assign(scene,
      state: %{scene.assigns.state | draft: @empty_draft, tag_text: "", parent_query: ""}
    )
    |> report_unsaved()
  end

  # Tells the store when the draft, shown or parked, starts or stops holding
  # text, so the window's × asks before throwing it away (T-45 part 2, old
  # Q-075). Typed text counts: title, description, tags, a half-typed tag
  # or parent. A due date, priority or status alone is a choice, not text.
  # The second form re-reports when the store's flag disagrees (a reset
  # that rebuilt the view).
  defp report_unsaved(scene),
    do: report_unsaved(scene, scene.assigns.state.reported_unsaved?)

  defp report_unsaved(%{assigns: %{state: state}} = scene, stored?) do
    unsaved? = draft_unsaved?(state)

    scene =
      if unsaved? != stored? or unsaved? != state.reported_unsaved? do
        ViewStore.set_new_todo_unsaved(unsaved?)
        assign(scene, state: %{state | reported_unsaved?: unsaved?})
      else
        scene
      end

    keep_draft(scene, unsaved?)
  end

  # The draft, shown or parked, is kept outside the dialog while it holds
  # text, so an app that dies (a crash, an OOM, a power cut) gives it back
  # at the next open, as an Edit's draft is (Merlinex M-676, F-561; M-662).
  # It goes when it stops holding text: Create, Cancel, a reset, or the
  # text deleted. Kept under one fixed key: the dialog has no TODO yet.
  defp keep_draft(%{assigns: %{state: state}} = scene, true) do
    carry = %{draft: state.draft, tag_text: state.tag_text, parent_query: state.parent_query}

    if carry == state.kept do
      scene
    else
      EditDraftStore.put(@draft_key, carry)
      assign(scene, state: %{state | kept: carry})
    end
  end

  defp keep_draft(%{assigns: %{state: %{kept: nil}}} = scene, false), do: scene

  defp keep_draft(%{assigns: %{state: state}} = scene, false) do
    EditDraftStore.drop(@draft_key)
    assign(scene, state: %{state | kept: nil})
  end

  defp draft_unsaved?(%{draft: draft} = state) do
    Enum.any?([draft.title, draft.description, state.tag_text, state.parent_query], &filled?/1) or
      draft.tags != []
  end

  defp filled?(text), do: is_binary(text) and String.trim(text) != ""

  # `ViewStore.discard_new_todo_draft/0` bumps the epoch: the reset path's
  # way to reach a draft that lives only here.
  defp adopt_draft_epoch(%{assigns: %{state: %{draft_epoch: epoch}}} = scene, epoch), do: scene

  defp adopt_draft_epoch(scene, epoch) do
    scene = discard_draft(scene)
    assign(scene, state: %{scene.assigns.state | draft_epoch: epoch})
  end

  # A parent typed but not picked is in plain view, like a half-typed tag,
  # but it can't be guessed: Create asks for a pick rather than making the
  # TODO top-level behind the user's back (QA B-188).
  defp submit(scene, route \\ :key) do
    state = scene.assigns.state

    if String.trim(state.parent_query) == "",
      do: submit_draft(scene, route),
      else: refused(scene, %{state | error: @unpicked_parent}, route)
  end

  defp submit_draft(scene, route) do
    draft = with_pending_tag(scene.assigns.state)
    # A parent deleted while the dialog was open is left out, not linked.
    parent = parent_todo(draft)
    draft = %{draft | parent_uuid: parent && parent.uuid}

    case Validate.new_todo_form(draft) do
      :ok ->
        # The tools bar amends this once the TODO has landed, if the filter
        # or a search hides it: only then can that be known (QA B-023).
        TodoStore.create_todo(draft)

        ViewStore.show_status(
          created_message(Validate.title(draft.title), parent && (parent.title || "Untitled"))
        )

        ViewStore.close_dialog()
        discard_draft(scene)

      {:error, message} ->
        state = %{scene.assigns.state | error: message}
        refused(scene, state, route)
    end
  end

  # Ctrl+Enter (QA B-147). An open list closes as it is. In the description
  # the field types its own newline for the key, and may have reported it
  # already: one trailing newline is dropped. The field is then written
  # with what the draft keeps ("" after a Create), so its late echo of the
  # newline is followed by the clean text and the draft ends up clean.
  defp create_by_shortcut(scene) do
    state = scene.assigns.state
    scene = if state.open_dropdown, do: close_dropdown(scene, state), else: scene
    in_description? = state.focused_field == :description_field

    scene =
      if in_description?,
        do:
          put_draft(scene, :description, String.replace_suffix(state.draft.description, "\n", "")),
        else: scene

    scene = submit(scene, :shortcut)
    description = scene.assigns.state.draft.description

    if in_description? or description == "",
      do: Scenic.Scene.put_child(scene, :description_field, description)

    scene
  end

  # The title takes the keyboard after a refusal (an unpicked parent's
  # list stays beside its field for a press, QA B-188). An Enter in the
  # title kept it; a Create press blurred whichever field had it, and that
  # field's `focus_lost` may still be on its way, so the title waits for it
  # (QA B-115). Ctrl+Enter blurred nothing, so the title takes it at once.
  defp refused(scene, %{focused_field: id} = state, :click) when id in @text_fields,
    do: elem(rerender(scene, %{state | refocus_title_after: id}), 1)

  defp refused(scene, state, :click), do: focus_title(scene, state)
  defp refused(scene, state, :key), do: elem(rerender(scene, state), 1)

  defp refused(scene, %{focused_field: id} = state, :shortcut) do
    if id in @text_fields and id != :title_field,
      do: Scenic.Scene.put_child(scene, id, :blur)

    focus_title(scene, state)
  end

  defp focus_title(scene, state) do
    Scenic.Scene.put_child(scene, :title_field, :focus)
    elem(rerender(scene, %{state | focused_field: :title_field, tag_query: nil}), 1)
  end

  # A tag typed but not yet Entered is in plain view in the field, and tags
  # cannot be edited after creation, so Create keeps it rather than dropping
  # it silently (QA B-018). A label lit by Down is kept in its place, as
  # Enter would take it (QA B-359).
  defp with_pending_tag(%{draft: draft} = state),
    do: %{draft | tags: TagEditor.with_pending(draft.tags, TagEditor.pending(state, draft.tags))}

  defp add_tag(scene, tag) do
    state = scene.assigns.state

    with {:added, tags} <- TagEditor.add(state.draft.tags, tag) do
      draft = %{state.draft | tags: tags}

      state = %{
        state
        | draft: draft,
          tag_query: "",
          tag_text: "",
          tag_scroll: 0,
          tag_highlight: nil
      }

      {:noreply, updated} = rerender(scene, state)
      take_field(updated, :tag_field)
      updated
    else
      :unchanged -> scene
    end
  end

  defp put_in_draft(scene, key, value) do
    state = scene.assigns.state
    %{state | draft: Map.put(state.draft, key, value)}
  end

  defp put_draft(scene, key, value) do
    state = %{scene.assigns.state | draft: Map.put(scene.assigns.state.draft, key, value)}
    assign(scene, state: state)
  end

  defp rerender(scene, state) do
    graph = render(state)

    {:noreply,
     scene |> assign(state: state, graph: graph) |> push_graph(graph) |> report_unsaved()}
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  # Closed, this draws *the same graph*, shifted off-screen. It must not return
  # an empty one: Scenic keys a child component by its position in the graph
  # and stops the ones whose key vanished, so an empty graph shuts down both
  # text fields — and a close landing while one is still initialising is the
  # "Scene exited or crashed before it was done initializing" that failed a
  # spex at random. Same primitives, same order, same keys, different
  # coordinates: the children are started once and live for the component's
  # lifetime.
  #
  # Deliberately not a group with a translate on it. That was tried on
  # 2026-08-30 and made the churn worse, because wrapping the content changed
  # the graph's shape and so changed every key inside it.
  defp render(%{frame: frame, draft: draft, error: error, open?: open?} = state) do
    offset = if open?, do: {0, 0}, else: {@parked, @parked}
    {ox, oy} = offset
    b = ModalShell.bounds(frame, panel(frame))
    bounds = %{b | x: b.x + ox, y: b.y + oy}
    pad = Theme.space(:lg)
    x = bounds.x + pad
    width = bounds.width - pad * 2
    control_h = Theme.height(:control)

    Graph.build()
    # ModalShell.overlay/4 always draws at the origin, and this one has to move.
    |> Scenic.Primitives.rect(frame.size.box,
      id: :dialog_scrim,
      fill: Theme.color(:scrim),
      input: [:cursor_button],
      translate: offset
    )
    |> ModalShell.panel(bounds, :dialog_panel,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      radius: Theme.radius() * 2
    )
    |> Scenic.Primitives.text(heading(parent_todo(draft)),
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {x, bounds.y + 40}
    )
    |> parent_line(parent_todo(draft), x, bounds.y + 40, width)
    |> error_text(error, x, bounds.y + 64)
    |> label("Title", x, bounds.y + 92)
    |> NamedComponent.add(
      TextField,
      %{
        # TextField lays out from its frame's *size* and is positioned by the
        # parent's translate — passing a pinned frame alone draws it at the
        # component's origin.
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, control_h}}),
        id: :title_field,
        mode: :single_line,
        input_mode: :direct,
        # Focused only by a press the hit test gives it, never one on a
        # dialog or scrim drawn over it (T-122, T-123, T-85, T-110).
        hit_test_press: true,
        undo_keys: true,
        initial_text: state.field_seed.title,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :title_field,
      translate: {x, bounds.y + 100}
    )
    |> label("Description", x, bounds.y + 160)
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, 96}}),
        id: :description_field,
        input_mode: :direct,
        hit_test_press: true,
        undo_keys: true,
        # Shift+Tab walks to Title (move_focus/2); unindenting the text it
        # left as well gave one key two meanings (Merlinex M-613, F-509).
        shift_tab_unindents: false,
        initial_text: state.field_seed.description,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :description_field,
      translate: {x, bounds.y + 168}
    )
    |> label("Tags", x, bounds.y + @tags_y - 8)
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {170, control_h}}),
        id: :tag_field,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        undo_keys: true,
        initial_text: "",
        # Says a label can be typed here, new or not (T-101). Drawn in the
        # field's placeholder grey, as the pane's "+ add a subtask…" is.
        placeholder: "+ tag",
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :tag_field,
      translate: {x, bounds.y + @tags_y}
    )
    |> TagEditor.draw_chips(draft.tags, tag_geometry(frame), {x, bounds.y + @tags_y})
    |> label("Priority", x, bounds.y + controls_y(frame) - 8)
    |> Dropdown.draw_control(dropdown_opts(state, :dialog_priority_select))
    |> label("Status", x + 180, bounds.y + controls_y(frame) - 8)
    |> Dropdown.draw_control(dropdown_opts(state, :dialog_status_select))
    |> label("Due", x + 360, bounds.y + controls_y(frame) - 8)
    |> label("Make subtask of\u2026", x, bounds.y + bounds.height - 64)
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {bounds.width - 250 - pad, control_h}}),
        id: :parent_field,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        undo_keys: true,
        initial_text: "",
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :parent_field,
      translate: {x, bounds.y + bounds.height - 56}
    )
    |> Button.draw(
      id: :cancel_todo,
      label: "Cancel",
      at: {bounds.x + bounds.width - 230, bounds.y + bounds.height - 56},
      width: 100,
      height: control_h
    )
    |> Button.draw(
      id: :create_todo,
      label: "Create",
      at: {bounds.x + bounds.width - 120, bounds.y + bounds.height - 56},
      width: 100,
      height: control_h,
      variant: :primary
    )
    |> NamedComponent.add(
      DatePicker,
      %{
        # As wide as Priority and Status, so a picked day ("Dec 18, 2026")
        # clears the arrow at the mono font's size (F-349).
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {160, control_h}}),
        id: :dialog_due_date,
        selected: draft.due_date,
        placeholder: "Due date",
        # The calendar marks the Settings zone's today, not UTC's (QA B-096).
        today: &TodoMe.Core.Clock.today/0,
        colors: Theme.date_picker_colors(),
        # The mono family at the size of the dropdowns beside it (F-349).
        font: Theme.font_name(),
        font_size: Theme.font_size(:body)
      },
      id: :dialog_due_date,
      translate: {x + 360, bounds.y + controls_y(frame)}
    )
    |> TagEditor.draw_band(state, draft.tags, tag_geometry(frame), {x, bounds.y + @tags_y})
    |> similar_column(state, bounds)
    |> Dropdown.draw_overlay(open_dropdown_opts(state))
  end

  # ── the parent (QA Q-025 piece a) ──────────────────────────────────────────

  # The draft's parent as the store holds it now: one deleted since the
  # dialog opened is no parent.
  defp parent_todo(%{parent_uuid: uuid}) when is_binary(uuid) do
    case Scenic.PubSub.get(Sources.todos()) do
      %{all: todos} -> Enum.find(todos, &(&1.uuid == uuid and not Map.get(&1, :deleted?, false)))
      _no_snapshot -> nil
    end
  end

  defp parent_todo(_draft), do: nil

  defp heading(nil), do: "New TODO"
  defp heading(_parent), do: "New subtask"

  @doc """
  What the status line says on Create. The tools bar amends this very text
  when the filter or a search hides the new TODO (QA B-023), so it builds
  it here too.
  """
  def created_message(title, nil), do: ~s(Created "#{title}")

  def created_message(title, parent_title),
    do: ~s(Created "#{title}" as a subtask of "#{parent_title}")

  # "↳ <parent>" on the heading's baseline, after it, and a × that takes
  # the parent off: the details pane's own parent line, beside the heading.
  defp parent_line(graph, nil, _x, _baseline, _width), do: graph

  defp parent_line(graph, parent, x, baseline, width) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    heading_size = Theme.font_size(:heading)
    %{metrics: heading_metrics} = Theme.font(heading_size)

    start =
      x + FontMetrics.width(heading(parent), heading_size, heading_metrics) + Theme.space(:md)

    clear_w = size + 10
    arrow = "\u21b3 "
    available = x + width - clear_w - Theme.space(:sm) - start

    label =
      arrow <>
        similar_title(
          parent.title || "Untitled",
          available - FontMetrics.width(arrow, size, metrics)
        )

    clear_x = start + FontMetrics.width(label, size, metrics) + Theme.space(:sm)
    top = baseline - size - 1

    graph
    |> Scenic.Primitives.text(label,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:text_muted),
      translate: {start, baseline}
    )
    |> Scenic.Primitives.rect({clear_w, size + 6},
      id: :dialog_parent_clear,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      input: [:cursor_button],
      translate: {clear_x, top - 2}
    )
    |> Scenic.Primitives.text("\u00d7",
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {clear_x + clear_w / 2, baseline}
    )
  end

  # ── "Make subtask of…" (QA Q-025 piece b) ──────────────────────────────────

  # The TODOs the draft could hang off, matched on what the field holds:
  # never the parent it already names.
  defp parent_choices(%{open?: true, parent_query: query, draft: draft}) do
    case Scenic.PubSub.get(Sources.todos()) do
      %{all: todos} ->
        Subtasks.parent_candidates(todos, nil, query,
          parent: draft.parent_uuid,
          limit: length(@similar_ids)
        )

      _no_snapshot ->
        []
    end
  end

  defp parent_choices(_state), do: []

  # ── the link picker (QA B-075) ────────────────────────────────────────────

  # The `[[query` still open in the description, if any: only while the
  # description has the keyboard (or a press on a row has just blurred it)
  # and still holds the text the query was found in.
  defp live_link_query(%{
         open?: true,
         link_query: %{text: text} = found,
         focused_field: field,
         draft: %{description: text}
       })
       when field in [:description_field, nil],
       do: found

  defp live_link_query(_state), do: nil

  # Three letters first, as the details editor's picker waits for.
  defp link_choices(state) do
    with %{query: query} <- live_link_query(state),
         true <- String.length(String.trim(query)) >= 3,
         %{all: todos} <- Scenic.PubSub.get(Sources.todos()) do
      Links.candidates(todos, nil, query, limit: length(@similar_ids))
    else
      _none -> []
    end
  end

  # Another client's write can change what the `[[` column offers. Undrawn,
  # Enter took whatever TODO now sat at the lit row's number, one never shown
  # (QA B-390): the column is redrawn, its lit row following its TODO, or
  # back to the first when that TODO is no longer offered.
  defp follow_link_lit(state) do
    case Enum.find_index(link_choices(state), &(&1.uuid == state.link_lit)) do
      nil -> %{state | link_highlight: 0, link_lit: nil}
      index -> %{state | link_highlight: index}
    end
  end

  # As the details editor's box says it, short forms for a narrow column.
  defp link_headings(query, links) do
    cond do
      String.length(String.trim(query)) < 3 ->
        ["Link a TODO: type 3+ letters of its title", "Link: type 3+ letters"]

      links == [] ->
        [~s(No TODO matches "#{String.trim(query)}"), "No match"]

      true ->
        ["Link to \u2014 click", "Link \u2014 click"]
    end
  end

  # The picked TODO's link replaces the `[[query`, and the caret goes just
  # after it.
  defp pick_link(scene, %{text: text} = found, %{uuid: uuid, title: title}) do
    {text, caret} = Links.complete(text, found, title, uuid)
    Scenic.Scene.put_child(scene, :description_field, text)
    Scenic.Scene.put_child(scene, :description_field, {:action, {:set_cursor, caret}})
    scene = put_draft(scene, :description, text)
    elem(rerender(scene, %{scene.assigns.state | link_query: nil}), 1)
  end

  # `text` is the open query's text with a newline typed at the caret, and
  # the column offers something: Enter, meant as a pick. Not in a window too
  # narrow for the column (800 px), where it would link a TODO never shown.
  defp enter_on_link(state, text) do
    with %{text: old, to: {line, col}} = found <- live_link_query(state),
         true <- text == newline_at(old, line, col),
         {_x, _width} <-
           similar_place(state.frame, ModalShell.bounds(state.frame, panel(state.frame))),
         [_ | _] = links <- link_choices(state) do
      {found, Enum.at(links, min(state.link_highlight, length(links) - 1))}
    else
      _no -> nil
    end
  end

  defp newline_at(text, line, col) do
    rows = String.split(text, "\n")
    row = Enum.at(rows, line - 1)
    row = String.slice(row, 0, col - 1) <> "\n" <> String.slice(row, (col - 1)..-1//1)
    rows |> List.replace_at(line - 1, row) |> Enum.join("\n")
  end

  defp rerender_parent_query(scene, query),
    do: elem(rerender(scene, settle_parent_query(scene.assigns.state, query)), 1)

  # An emptied field (a pick, Esc, or the text deleted) answers B-188's
  # refusal, so its message goes with it.
  defp settle_parent_query(%{error: @unpicked_parent} = state, query) do
    if String.trim(query) == "",
      do: %{state | parent_query: query, error: nil},
      else: %{state | parent_query: query}
  end

  defp settle_parent_query(state, query), do: %{state | parent_query: query}

  # Empties a one-line field. Contrib's text put keeps the scroll a long text
  # left, so the empty field's caret sat off its left edge until the next key
  # (QA B-245, B-244's twin). An empty settings put clamps the scroll to 0.
  # Contrib's text put keeps the old selection, and drawing a selection
  # past the end of "" crashed the field for the rest of the session: any
  # Enter with text selected (QA B-360). The caret move clears it first.
  defp clear_field(scene, id) do
    Scenic.Scene.put_child(scene, id, {:action, {:set_cursor, {1, 1}}})
    Scenic.Scene.put_child(scene, id, "")
    Scenic.Scene.put_child(scene, id, {:update_settings, %{}})
  end

  # Empties a field whose text was just taken (a tag chip, a picked parent),
  # and forgets its history with it: otherwise Ctrl+Z in the empty field
  # walked back into the taken text ("hom", "ho"), and Enter or Create
  # stored the fragment (T-89, QA F-022). Esc's clear keeps the history: it
  # threw text away, and Ctrl+Z bringing it back is undo.
  defp take_field(scene, id) do
    clear_field(scene, id)
    Scenic.Scene.put_child(scene, id, {:action, :clear_history})
  end

  # The draft becomes a subtask of `parent`, as the pane's "New subtask…"
  # makes it, and the similar titles come back.
  defp pick_parent(scene, parent) do
    take_field(scene, :parent_field)
    state = put_in_draft(scene, :parent_uuid, parent.uuid)
    elem(rerender(scene, settle_parent_query(state, "")), 1)
  end

  # ── similar titles (QA B-067) ──────────────────────────────────────────────

  @similar_row_h 26
  @similar_min_w 240
  @similar_max_w 380

  defp hidden?(uuid) do
    case Scenic.PubSub.get(Sources.todos()) do
      %{visible: visible} -> not Enum.any?(visible, &(&1.uuid == uuid))
      _no_snapshot -> false
    end
  end

  # From the retained snapshot, so the dialog needs no subscription of its own.
  defp similar_to(title) do
    case Scenic.PubSub.get(Sources.todos()) do
      %{all: todos} -> Similar.titles(title, todos, limit: length(@similar_ids))
      _no_snapshot -> []
    end
  end

  # Beside the panel, right if there is room, else left: anywhere over the
  # panel would cover a field or take a click meant for one.
  defp similar_column(graph, %{open?: true} = state, bounds) do
    # The candidates end level with the panel's foot, beside their field.
    # `query` is what each list was matched on, so a row can show the word
    # it was listed for (QA B-382).
    parent_query = String.trim(state.parent_query)

    {kind, heading, todos, top, query} =
      case {live_link_query(state), parent_choices(state)} do
        {%{query: query}, _choices} ->
          links = link_choices(state)
          {:link, link_headings(query, links), links, bounds.y + 168, query}

        # A parent query that matches nothing says so, as the pane's does:
        # Create asks for a pick from a list, so the list can't just vanish
        # (QA B-439).
        {nil, []} when parent_query != "" ->
          {:no_parent, [~s(No TODO matches "#{parent_query}"), "No match"], [],
           bounds.y + bounds.height - 28, parent_query}

        {nil, []} when state.similar_hidden? ->
          {:similar, nil, [], nil, nil}

        {nil, []} ->
          {:similar, ["Similar TODOs \u2014 click to open", "Similar \u2014 click to open"],
           state.similar, bounds.y + 76, state.draft.title}

        {nil, choices} ->
          {:parent, ["Make subtask of \u2014 click to choose", "Subtask of \u2014 click one"],
           choices, bounds.y + bounds.height - 28 - length(choices) * @similar_row_h,
           state.parent_query}
      end

    case {todos, similar_place(state.frame, bounds)} do
      {[], {x, width}} when kind in [:link, :no_parent] ->
        draw_similar(graph, heading, [], x, top, width, query)

      {[], _place} ->
        graph

      {todos, nil} when kind == :parent ->
        unseen_pick_note(graph, todos, bounds, query)

      {_todos, nil} ->
        graph

      {todos, {x, width}} when kind == :link ->
        draw_similar(
          graph,
          heading,
          todos,
          x,
          top,
          width,
          query,
          min(state.link_highlight, length(todos) - 1)
        )

      {todos, {x, width}} ->
        draw_similar(graph, heading, todos, x, top, width, query)
    end
  end

  defp similar_column(graph, _state, _bounds), do: graph

  # No room for the column (an 800 px window), yet Enter still picks the
  # first candidate: the line above the field names it (QA B-211).
  defp unseen_pick_note(graph, [first | rest], bounds, query) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    prefix = "Enter picks: "
    more = if rest == [], do: "", else: " (+#{length(rest)} more)"
    right = bounds.x + bounds.width - Theme.space(:lg)
    # Clear of the "Make subtask of…" label at the panel's left.
    available =
      bounds.width - Theme.space(:lg) * 2 - 140 -
        FontMetrics.width(prefix <> more, size, metrics)

    Scenic.Primitives.text(graph, prefix <> picker_title(first.title, query, available) <> more,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:accent),
      text_align: :right,
      translate: {right, bounds.y + bounds.height - 64}
    )
  end

  defp similar_place(frame, bounds) do
    {window_w, _h} = frame.size.box
    gap = Theme.space(:md)
    right_x = bounds.x + bounds.width + gap
    right_w = min(window_w - right_x - gap, @similar_max_w)
    left_w = min(bounds.x - gap * 2, @similar_max_w)

    cond do
      right_w >= @similar_min_w -> {right_x, right_w}
      left_w >= @similar_min_w -> {bounds.x - gap - left_w, left_w}
      true -> nil
    end
  end

  # `headings` is longest first: the first that fits the column is drawn, so a
  # narrow window gets the short one rather than text over the border (QA B-187).
  # `lit` is the link row Down/Up lit, which Enter picks (QA B-075).
  defp draw_similar(graph, headings, todos, x, top, width, query, lit \\ nil) do
    size = Theme.font_size(:small)
    height = 24 + length(todos) * @similar_row_h + 4
    heading = fit_heading(headings, width - 24)

    # Pressable, so a press on the heading or between two rows stops here
    # rather than on the scrim, which would close the dialog (QA B-198).
    graph
    |> Scenic.Primitives.rect({width, height},
      id: :similar_box,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:accent)},
      input: [:cursor_button],
      translate: {x, top}
    )
    |> Scenic.Primitives.text(heading,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:text_muted),
      translate: {x + 10, top + 17}
    )
    |> then(fn g ->
      todos
      |> Enum.with_index()
      |> Enum.zip(@similar_ids)
      |> Enum.reduce(g, fn {{todo, index}, id}, acc ->
        row_y = top + 24 + index * @similar_row_h
        status = Status.label(todo.status)
        lit? = index == lit

        acc
        |> Scenic.Primitives.rect({width - 4, @similar_row_h - 2},
          id: id,
          fill: Theme.color(if lit?, do: :cursor, else: :surface_raised),
          stroke: {1, Theme.color(if lit?, do: :accent, else: :surface_raised)},
          input: [:cursor_button],
          translate: {x + 2, row_y}
        )
        |> Scenic.Primitives.text(picker_title(todo.title, query, width - 112),
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(:text),
          translate: {x + 10, row_y + 17}
        )
        |> Scenic.Primitives.text(status,
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(similar_status_color(todo.status)),
          text_align: :right,
          translate: {x + width - 10, row_y + 17}
        )
      end)
    end)
  end

  defp fit_heading([last], available), do: similar_title(last, available)

  defp fit_heading([heading | shorter], available) do
    %{metrics: metrics} = Theme.font(Theme.font_size(:small))

    if FontMetrics.width(heading, Theme.font_size(:small), metrics) <= available,
      do: heading,
      else: fit_heading(shorter, available)
  end

  # Done stands out: a finished duplicate is the one most worth noticing.
  defp similar_status_color("done"), do: :success
  defp similar_status_color("cancelled"), do: :warning
  defp similar_status_color(_open), do: :text_muted

  # A picker row's title. Cut at the row's edge, a long title listed for a
  # word deep inside it showed no sign of why it was listed, so a match past
  # the cut is shown from its word on, after a "…", as in the details
  # pane's pickers (QA B-382).
  defp picker_title(title, query, available) do
    title = title || ""
    short = similar_title(title, available)
    # The cut's "…" is not the title's.
    shown = String.length(short) - 1

    case Similar.match_span(query, title) do
      {at, len} when short != title and at + len > shown ->
        size = Theme.font_size(:small)
        %{metrics: metrics} = Theme.font(size)
        room = available - FontMetrics.width("\u2026", size, metrics)
        "\u2026" <> similar_title(String.slice(title, at..-1//1), room)

      _shown_or_none ->
        short
    end
  end

  defp similar_title(title, available) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    title = title || ""
    # Whole when it fits: the cut keeps room for its "…" (QA B-384).
    fits? = FontMetrics.width(title, size, metrics) <= available

    case not fits? and FontMetrics.shorten(title, available, size, metrics, terminator: "…") do
      false -> title
      ^title -> title
      # No gap before a cut's "…" (QA B-255, as B-241).
      shortened when is_binary(shortened) -> String.replace(shortened, ~r/\s+…$/u, "…")
      _unmeasurable -> String.slice(title, 0, 40)
    end
  end

  # The tag editor's place in the panel: its first chip row beside the
  # 170px field, and the label band between the tags row and the controls.
  defp tag_geometry(frame) do
    %{
      chips_x: @chips_x,
      width: elem(@panel, 0) - Theme.space(:lg) * 2,
      band_dy: @band_y - @tags_y,
      band_h: @band_h - squeeze(frame),
      max_rows: @max_chip_rows
    }
  end

  # The panel, the controls row and the band's give in a short window (QA
  # B-025). Everything below the band is placed from these, so it rises as
  # one; the rows above the band keep their places.
  defp panel(frame), do: {elem(@panel, 0), elem(@panel, 1) - squeeze(frame)}
  defp controls_y(frame), do: @controls_y - squeeze(frame)

  defp squeeze(frame) do
    {_width, height} = frame.size.box
    (elem(@panel, 1) + 2 * @squeeze_margin - height) |> max(0) |> min(@max_squeeze) |> round()
  end

  # The tag field's top-left corner on screen, open.
  defp tag_origin(state) do
    b = ModalShell.bounds(state.frame, panel(state.frame))
    {b.x + Theme.space(:lg), b.y + @tags_y}
  end

  # Geometry for one of the dialog's dropdowns, shared by the drawing and the
  # hit-testing. Both open upward: they sit near the foot of the panel, and
  # the priority ladder is eleven rows deep.
  #
  # The ids are prefixed because this dialog is a *permanent* layer that parks
  # itself off-screen rather than disappearing, so its controls are in the
  # semantic table even when it is closed. Sharing `:status_select` with
  # `TodoDetailsPane` meant `click_element` could resolve either one, and a
  # spex that meant the pane sometimes clicked a control parked at -20000
  # instead ("`:status_select` never opened its option list").
  defp dropdown_opts(%{frame: frame, draft: draft} = state, id) do
    # The same parking offset `render/1` applies. Without it these two
    # controls stayed at their real coordinates while the rest of the dialog
    # was parked, so a *closed* dialog drew a stray "No priority" and
    # "Untriaged" over the middle of the list — visible in a screenshot on
    # 2026-08-30 and invisible to every spex, because none of them asserts
    # what is *absent*.
    {ox, oy} = if state.open?, do: {0, 0}, else: {@parked, @parked}
    b = ModalShell.bounds(frame, panel(frame))
    bounds = %{b | x: b.x + ox, y: b.y + oy}
    x = bounds.x + Theme.space(:lg)

    {at_x, items, selected} =
      case id do
        :dialog_priority_select -> {x, @priorities, draft.priority}
        :dialog_status_select -> {x + 180, Status.options(), draft.status}
      end

    [
      id: id,
      items: items,
      selected: selected,
      at: {at_x, bounds.y + controls_y(frame)},
      width: 160,
      open?: state.open_dropdown == id,
      focused?: state.focused_field == id,
      hover: state.hover,
      frame: frame,
      direction: :up
    ]
  end

  defp open_dropdown_opts(%{open_dropdown: nil}), do: nil
  defp open_dropdown_opts(state), do: dropdown_opts(state, state.open_dropdown)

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
