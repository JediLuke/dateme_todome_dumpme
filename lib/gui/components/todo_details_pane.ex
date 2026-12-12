defmodule TodoMe.GUI.Components.TodoDetailsPane do
  @moduledoc """
  The open TODO: its metadata, its body, its history, and the editor.

  Two rules shape this component.

  **Metadata saves immediately.** Status, priority and dates each go straight
  to the store when changed — merlinex's spec is explicit that metadata has no
  Save button, and it is right: choosing "blocked" from a dropdown is a
  decision, not a draft.

  **The editor's draft is local and survives snapshots.** Title,
  description and labels are edited together and saved together, so they
  are held here until Save. The labels use the New TODO dialog's tag field,
  chips and band through `TagEditor` (QA B-068). While editing, incoming TODO snapshots are *not* allowed to
  re-render this pane: the pane would rebuild the text fields under the
  cursor, which in pass 1 restarted them per keystroke and inserted text
  backwards (`DEEP_DIVE.md` D4c).

  It also implements `handle_cast({:focus, id})`, because `LukesDropDown`
  casts that to its parent when it opens and a component without the clause
  dies on the first click of the status dropdown (D4a).

  Tab and Shift+Tab move between the title, the description and the tag
  field (QA B-032).
  A `TextField` knows nothing about its neighbours, so while the editor is
  open this pane requests `:key` and moves focus itself, as `NewTodoDialog`
  does. Which field has it is `editor_field`, kept from the fields' own
  focus events (clicks) and from the moves made here, since `put_child`
  focus emits none. In `:direct` mode the field inserts no tab character
  for either key, so there is nothing to strip.
  """

  use Scenic.Component
  use TodoMe.GUI.CoalescedRender

  alias Scenic.Graph
  alias ScenicWidgets.{DatePicker, TextField}
  alias TodoMe.Core.{Blockers, Dates, History, Links, Query, Similar, Status, Subtasks, Tags}
  alias TodoMe.Core.Validate
  alias TodoMe.GUI.{Commands, NamedComponent, Theme}
  alias TodoMe.GUI.Widgets.{Button, Dropdown, FieldText, RoundedTile, TagEditor, TagsRow}
  alias TodoMe.RadixCache.{EditDraftStore, Sources, TodoStore, ViewStore}

  # The Fibonacci ladder to 89, per DEVIATIONS T14. flamelex ran to 610; the
  # cap is a usability decision, and it belongs at the same rung here and in
  # `NewTodoDialog` — the two lists drifted to 21 and 13 once already. Its
  # two end hints too: lower is more urgent, the reverse of what many assume
  # (QA B-341).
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

  @history_shown 4

  # The Subtasks section shows a window of this many children; "+ N more" and
  # "N earlier" page it (QA B-053).
  @subtask_rows 4
  # What an empty Subtasks section lends the description: its heading then
  # sits 34 px above the subtask field, at `top + 134`.
  @lent_subtask_room 100

  # Where the viewer's Description section starts.
  @body_top 264
  # Where the Due and Planned pickers sit.
  @dates_y 212

  # Far enough outside any viewport that neither pixels nor clicks reach it.
  @parked -20_000
  # "Make subtask of…" (QA Q-025 piece c): right of New subtask…, its
  # candidates stacked above it; in a narrower pane, right of the subtask
  # rows with its candidates below it (QA B-191).
  @parent_pick_x 390
  @parent_pick_rows_x 270
  @parent_pick_min_w 160
  @parent_pick_max_w 260
  @parent_pick_row_h 26
  @parent_pick_ids [:parent_pick_0, :parent_pick_1, :parent_pick_2, :parent_pick_3]
  # "+ blocked by…" sits in the foot, right of Delete (QA B-275 piece 3b).
  @blocker_pick_x 330
  @blocker_pick_ids [:blocker_pick_0, :blocker_pick_1, :blocker_pick_2, :blocker_pick_3]
  # The description editor's `[[` picker (QA B-075 piece 3).
  @link_pick_ids [:link_pick_0, :link_pick_1, :link_pick_2, :link_pick_3, :link_pick_4]
  @link_pick_w 380
  @editor_fields [:title_editor, :description_editor, :tag_editor]

  @modifier_keys ~w(key_leftshift key_rightshift key_leftctrl key_rightctrl key_leftalt key_rightalt)a

  @editor_fields [:title_editor, :description_editor, :tag_editor]
  # Long enough for a pressed field's `focus_gained` to land (QA B-125).
  @keep_typing_ms 120

  # The pane's own fields, as the view store's focus names them: the ones a
  # dialog's close hands back from `:list` (`:open_held`).
  @pane_fields [:subtask, :parent_pick, :blocker_pick]
  @pane_field_ids [:subtask_field, :parent_pick_field, :blocker_pick_field]
  # How long after a field's blur a menu opening counts as the press
  # that blurred it (T-181).
  @menu_blur_ms 500
  @pane_field_ids [
    subtask: :subtask_field,
    parent_pick: :parent_pick_field,
    blocker_pick: :blocker_pick_field
  ]
  # A second press on the same TODO's Complete within this is the same click.
  @double_click_ms 500

  # The editor's tag block: label, field, and the label band below it.
  @editor_tags_h 160

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}, keys?: keys?} = data) when is_boolean(keys?),
    do: {:ok, data}

  def validate(%{frame: %Widgex.Frame{}} = data) when not is_map_key(data, :keys?),
    do: {:ok, data}

  def validate(other), do: {:error, "TodoDetailsPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame} = data, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    view = Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil, editing?: false}

    state = %{
      frame: frame,
      # A host (Merlinex) takes the keyboard away while something of its own
      # needs it, a dialog over the workspace: `keys?: false` from the
      # workspace's root. The pane asks for keys itself while editing, so it
      # must give them up too, or one Escape meant for the host's dialog also
      # cancelled the edit and dropped the draft (Merlinex M-142, F-095).
      host_keys?: Map.get(data, :keys?, true),
      todos: todos,
      view: view,
      draft: nil,
      # The editor fields' params, fixed while editing: a changed param
      # re-inits a TextField in place, dropping its focus (QA B-069), and the
      # tag band rerenders on every tag keystroke.
      field_seed: nil,
      # The title and description as they were when this edit began. Unlike
      # `field_seed` it survives a view switch (the carry): Save compares it
      # with what is stored now, to find a field both the user and another
      # client changed (Merlinex M-331, F-253).
      edit_base: nil,
      # The stored title / description a Save already warned about; the next
      # Save over the same stored text overwrites it (M-331).
      overwrite_warned: %{},
      # The editor fields' sizes: `editor_born` is in their params, fixed
      # for the edit session; `editor_sent` is what `size_editor_fields/1`
      # last gave them in place (QA B-203, B-340).
      editor_born: nil,
      editor_sent: nil,
      open_dropdown: nil,
      hover: nil,
      editor_field: :title_editor,
      # A refused mouse Save hands the title the keyboard once the press has
      # blurred the field that had it (QA B-116).
      refocus_title: false,
      # `{ref, route, draft}` of a Save the store hasn't answered: the editor
      # closes on its `{ref, :ok}`, so a refused write keeps the draft (QA
      # B-436).
      pending_save: nil,
      # The field a press outside it last blurred: a press on the editor's
      # empty background gives it the keyboard back (QA B-125).
      blurred_field: nil,
      # A menubar menu is open over the editor, or a dialog has just closed:
      # their presses reach the description under them too (QA B-152).
      pointer_guard?: false,
      tag_text: "",
      tag_query: nil,
      tag_scroll: 0,
      tag_highlight: nil,
      subtask_offset: 0,
      subtask_reveal: nil,
      history_offset: 0,
      # What the subtask field holds: a half-typed subtask is unsaved text
      # too, and holds the pane on its TODO (QA Q-031).
      subtask_text: "",
      # What "make subtask of…" holds: 3+ characters list the TODOs this one
      # could hang off (QA Q-025 piece c).
      parent_query: "",
      # What "+ blocked by…" holds: 3+ characters list the TODOs this one
      # could wait on (QA B-275 piece 3b).
      blocker_query: "",
      # The pane field that had the keyboard when a dialog opened over it:
      # it gets the keyboard back when the dialog goes (QA F-025, T-93).
      return_field: nil,
      # The `[[query` the description's caret is in, and the text it was
      # found in (`Core.Links.open_query/2`): the link picker (QA B-075).
      link_query: nil,
      # The picker row Down/Up lit, which Enter picks; the first at first.
      link_highlight: 0,
      # The open TODO has an Edit kept from a death of the app (M-662):
      # the viewer says so before Edit is pressed (Merlinex M-675, F-573).
      kept_draft?: kept_draft?(view)
    }

    state = sync_draft(state)
    graph = render(state)

    scene =
      scene
      |> assign(state: state, graph: graph)
      |> push_graph(graph)
      |> size_pickers()
      |> size_editor_fields()

    if state.host_keys? and wants_keys?(view), do: request_input(scene, [:key])
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # ── snapshots ─────────────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    old = scene.assigns.state
    state = %{old | todos: todos} |> reveal_subtask() |> newest_history_on_growth(old)
    {scene, state} = saved(scene, state)
    scene = reset_pickers_on_refusal(scene, old.todos, state)

    # An external change while the user is typing must not rebuild the fields
    # they are typing into. The draft wins until it is saved or cancelled.
    # The `[[` picker is redrawn, as each keystroke in its query redraws it.
    if state.view.editing? do
      {:noreply, redraw_link_rows(scene, old, state)}
    else
      {scene, state} = let_go_of_vanished(scene, old, state)
      {:noreply, rerender(scene, sync_draft(state))}
    end
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    scene = settled_by(scene, view)
    old = scene.assigns.state.view
    state = %{scene.assigns.state | view: view}

    # The press on a dialog's button can reach the field under it after the
    # dialog has gone: the guard outlasts it by a moment, as for a menu.
    # A half-typed subtask gets the keyboard back too: the dialog took it,
    # and `:list` left every key a list command (QA B-230).
    state =
      if Map.get(old, :dialog) != nil and Map.get(view, :dialog) == nil do
        Process.send_after(self(), :pointer_settled, 150)
        Process.send_after(self(), :open_held, @keep_typing_ms)
        %{state | pointer_guard?: true}
      else
        state
      end

    # A dialog opening over an open Status or Priority list closes it: the
    # list holds the pointer, so a press through the dialog's scrim picked a
    # row and wrote it while "Quit TodoMe?" was up (QA F-019, T-86).
    opened_dialog? =
      Map.get(view, :dialog) != nil and Map.get(view, :dialog) != Map.get(old, :dialog)

    # Which of the pane's fields the dialog took the keyboard from: the
    # store hands it back as `:list` (`ViewStore`'s `:close_dialog`), and
    # `:open_held` gives it to that field, not the first with text (T-93).
    # A dialog a ⋯ row opened reads `:list`, since the ⋯ press blurred the
    # field: the one ⋯ took the keyboard from goes back, empty or not
    # (shell spec §4, T-183).
    state =
      if opened_dialog? and Map.get(old, :dialog) == nil,
        do: %{state | return_field: dialog_return_field(scene, old.focus)},
        else: state

    closed_list? = opened_dialog? and state.open_dropdown != nil
    if closed_list?, do: release_input(scene)
    state = if closed_list?, do: %{state | open_dropdown: nil, hover: nil}, else: state

    # So does an open date picker's calendar: it captured the pointer, so a
    # press through the scrim turned its month or wrote a day (T-86 part 2).
    # A closed picker ignores the message.
    if opened_dialog? do
      Scenic.Scene.put_child(scene, :due_date, :close)
      Scenic.Scene.put_child(scene, :planned_date, :close)
    end

    # An open held back for the text here came from a press that blurred
    # the field being typed in, whose `focus_lost` may land after this
    # snapshot: the keyboard goes back a moment later (QA B-168).
    if Map.get(view, :held_opens, 0) != Map.get(old, :held_opens, 0),
      do: Process.send_after(self(), :open_held, @keep_typing_ms)

    changed_todo? = view.selected_uuid != old.selected_uuid
    entered_edit? = view.editing? and not old.editing?
    left_edit? = old.editing? and not view.editing?

    # The editor's Tab ring, and Ctrl+Z in any of the pane's fields, need
    # the keyboard only while one of them has it (QA B-160, B-228).
    if state.host_keys? and wants_keys?(view) != wants_keys?(old) do
      if wants_keys?(view),
        do: request_input(scene, [:key]),
        else: unrequest_input(scene, [:key])
    end

    if changed_todo? or entered_edit? or left_edit? do
      # A list left open belongs to the TODO it was opened on. Carrying it to
      # the next one would show a menu nobody asked for, over values that are
      # no longer the ones it was listing. Release the capture with it.
      if state.open_dropdown != nil, do: release_input(scene)
      # So does a half-typed subtask: kept, Enter on the next TODO filed it
      # under the wrong parent (QA B-044). Its history goes too: kept, one
      # Ctrl+Z in the next TODO's field brought the last one's text back to
      # be filed there (T-100, QA F-026), and the queries' brought back a
      # query for a TODO no longer open.
      if changed_todo?, do: take_field(scene, :subtask_field)
      if changed_todo?, do: take_field(scene, :parent_pick_field)
      if changed_todo?, do: take_field(scene, :blocker_pick_field)
      if changed_todo?, do: let_go_if_closed(scene, view)

      state = %{
        state
        | open_dropdown: nil,
          hover: nil,
          editor_field: :title_editor,
          refocus_title: false,
          pending_save: nil,
          blurred_field: nil,
          tag_text: "",
          tag_query: nil,
          tag_scroll: 0,
          tag_highlight: nil,
          # A Save or Cancel that left the Edit drops its draft after this
          # render (`report_unsaved/1`): no sign for it.
          kept_draft?: if(left_edit? and not changed_todo?, do: false, else: kept_draft?(view))
      }

      state =
        if changed_todo?,
          do: %{
            state
            | subtask_offset: 0,
              subtask_reveal: nil,
              # A field a dialog took the keyboard from belonged to the
              # TODO now gone: a Delete's close handed it back to the box
              # of a TODO deleted, its pane closed, and `n`, a title and
              # Enter went nowhere (QA F-275, Merlinex M-356).
              return_field: nil,
              history_offset: 0,
              subtask_text: "",
              parent_query: "",
              blocker_query: "",
              link_query: nil
          },
          else: state

      scene = scene |> rerender(sync_draft(state)) |> report_unsaved()
      # The fields exist only once the queued `:render_now` has built them;
      # a message sent now is served after it (QA B-117).
      if entered_edit?, do: send(self(), :focus_title)
      # An Edit of this TODO the app died holding comes back into the
      # fields, after the title has taken the keyboard (Merlinex M-662).
      if entered_edit?, do: send(self(), {:restore_edit_draft, EditDraftStore.get(view.selected_uuid)})
      {:noreply, scene}
    else
      if closed_list?,
        do: {:noreply, rerender(scene, state)},
        else: {:noreply, assign(scene, state: state)}
    end
  end

  def handle_info(:render_now, scene),
    do: {:noreply, scene |> render_now() |> size_pickers() |> size_editor_fields()}

  def handle_info({:end_pick_hold, ref}, scene),
    do: {:noreply, Dropdown.end_pick_hold(scene, ref)}

  # No field had the keyboard when Save was refused, so no `focus_lost` came
  # to hand it to the title (QA B-116). The search bar pressed meanwhile
  # keeps the keys, and the flag goes, or a later blur would hand them to
  # the title after all (QA B-427, as B-426).
  def handle_info(:refocus_title, %{assigns: %{state: %{refocus_title: true} = state}} = scene) do
    if Map.get(state.view, :focus) in [:list, :details],
      do: {:noreply, focus_title(scene)},
      else: {:noreply, assign(scene, state: %{state | refocus_title: false})}
  end

  def handle_info(:refocus_title, scene), do: {:noreply, scene}

  # A press on empty editor space is not a request to stop typing: the
  # keyboard goes back to the field it blurred, if nothing has taken it
  # since (QA B-125). The tag field's label band stays shut, as any popup's
  # does after a press outside it; typing opens it again (QA B-201). The
  # search bar pressed meanwhile keeps the keys (QA B-426, as B-269).
  def handle_info(:keep_typing, %{assigns: %{state: state}} = scene) do
    case state do
      %{view: %{editing?: true, focus: :details}, editor_field: id, blurred_field: id}
      when id in [:title_editor, :description_editor, :tag_editor] ->
        Scenic.Scene.put_child(scene, id, :focus)
        {:noreply, assign(scene, state: %{state | blurred_field: nil})}

      _state ->
        {:noreply, scene}
    end
  end

  # A miss on a picker's box hands the keyboard back to its field (QA
  # B-194), unless something else has taken it since: the search bar
  # pressed within the window kept nothing, and its text went into the
  # query (QA B-426). The field's blur released the focus to `:list`.
  def handle_info(:keep_picking_parent, %{assigns: %{state: state}} = scene) do
    if not state.view.editing? and Map.get(state.view, :focus) in [:list, :parent_pick] and
         String.trim(state.parent_query) != "" do
      ViewStore.set_focus(:parent_pick)
      Scenic.Scene.put_child(scene, :parent_pick_field, :focus)
    end

    {:noreply, scene}
  end

  # See `focus_unless_under_box/3`: the press was the field's unless the box
  # was pressed around the same time. The search bar pressed meanwhile keeps
  # the keys (QA B-428, as B-427); "+ blocked by…" may still show as the
  # focus until its blur's release lands.
  def handle_info({:settle_field_press, field, focus, at}, scene) do
    pressed_at = scene.assigns[:box_pressed_at]

    cond do
      is_integer(pressed_at) and abs(pressed_at - at) <= @keep_typing_ms ->
        # The press was the box's: an open held back meanwhile runs now.
        if scene.assigns[:held_while_settling], do: send(self(), :open_held)
        {:noreply, assign(scene, settling: nil, held_while_settling: false)}

      Map.get(scene.assigns.state.view, :focus) not in [:list, :blocker_pick, focus] ->
        {:noreply, assign(scene, settling: nil, held_while_settling: false)}

      true ->
        ViewStore.set_focus(focus)
        Scenic.Scene.put_child(scene, field, :focus)
        # Until the snapshot shows this focus, `:open_held` must still wait.
        {:noreply, assign(scene, settling: {:granted, focus, at})}
    end
  end

  def handle_info(:keep_picking_blocker, %{assigns: %{state: state}} = scene) do
    if not state.view.editing? and Map.get(state.view, :focus) in [:list, :blocker_pick] and
         String.trim(state.blocker_query) != "" do
      ViewStore.set_focus(:blocker_pick)
      Scenic.Scene.put_child(scene, :blocker_pick_field, :focus)
    end

    {:noreply, scene}
  end

  # A field press still settling decides instead (QA B-407).
  def handle_info(
        :open_held,
        %{
          assigns: %{
            settling: {_phase, _focus, _at},
            state: %{view: %{editing?: false, focus: :list}, open_dropdown: nil}
          }
        } = scene
      ) do
    if settling_press?(scene),
      do: {:noreply, assign(scene, held_while_settling: true)},
      else: handle_info(:open_held, assign(scene, settling: nil))
  end

  # After a theme switch (T-179, see `keep_keyboard/2`): unless something
  # has taken the keyboard since, the field it came from has it back.
  def handle_info({:keep_carried_focus, focus}, %{assigns: %{state: state}} = scene) do
    case state do
      # The store still names the field: only the widget lost its focus.
      %{view: %{editing?: false, focus: ^focus}, open_dropdown: nil} when focus in @pane_fields ->
        field = Keyword.fetch!(@pane_field_ids, focus)
        if drawn?(state, field), do: Scenic.Scene.put_child(scene, field, :focus)
        {:noreply, scene}

      %{view: %{editing?: false, focus: :list}, open_dropdown: nil} ->
        return_field = if focus in @pane_fields, do: focus
        handle_info(:open_held, assign(scene, state: %{state | return_field: return_field}))

      _state ->
        {:noreply, scene}
    end
  end

  # A switch refused, or the open TODO's own row pressed, while text here is
  # unsaved: you stay where you were, keyboard included. The editor field
  # the press blurred, or the half-typed subtask's field once the keyboard
  # has gone to the list (QA B-168). Only while the editor still holds the
  # focus: a press on the search bar also lands on the tools bar's bare
  # background, and its keep-typing must not take the keys back (QA B-269).
  def handle_info(:open_held, %{assigns: %{state: state}} = scene) do
    case state do
      %{view: %{editing?: true, focus: :details} = view, editor_field: id, blurred_field: id}
      when id != nil ->
        if Map.get(view, :dialog), do: {:noreply, scene}, else: {:noreply, focus_editor(scene)}

      # Without a subtask draft, a "make subtask of…" query is the text
      # here: its box stayed up while its keys ran list commands (QA B-231).
      # Only with a TODO open: the fields belong to it (QA F-275).
      %{
        view: %{editing?: false, focus: :list, selected_uuid: uuid},
        subtask_text: text,
        open_dropdown: nil
      }
      when is_binary(uuid) ->
        # Only to a field that is drawn: in a window too short for it the
        # text stays where it is, parked, and the list keeps the keyboard,
        # or Keep editing typed into a field nobody could see (QA F-023,
        # T-86 part 2b).
        # The field a dialog took the keyboard from goes first, if it still
        # holds text (QA F-025, T-93); then the fixed order.
        fields = [
          {:subtask, not Validate.blank?(text), :subtask_field},
          {:parent_pick, String.trim(state.parent_query) != "", :parent_pick_field},
          {:blocker_pick, String.trim(state.blocker_query) != "", :blocker_pick_field}
        ]

        # That one goes back empty too: its outline and caret said typing
        # goes there (shell spec §4, T-181).
        {back, rest} =
          Enum.split_with(fields, fn {focus, _, _} -> focus == state.return_field end)

        back = Enum.map(back, fn {focus, _, field} -> {focus, true, field} end)

        case Enum.find(back ++ rest, fn {_, text?, _} -> text? end) do
          {focus, _, field} ->
            if drawn?(state, field) do
              ViewStore.set_focus(focus)
              Scenic.Scene.put_child(scene, field, :focus)
            end

          nil ->
            :ok
        end

        {:noreply, assign(scene, state: %{state | return_field: nil})}

      _state ->
        {:noreply, scene}
    end
  end

  # After a label is picked from the band by mouse (QA B-143): the field
  # types again and the band offers the rest, unless something else has
  # taken the keyboard since (the search bar: QA B-426).
  def handle_info(:keep_tag_typing, scene), do: handle_info({:keep_tag_typing, 0}, scene)

  # `scroll`: where the band's "+N more" pill left it (T-131 A2b).
  def handle_info({:keep_tag_typing, scroll}, %{assigns: %{state: state}} = scene) do
    case state do
      %{
        view: %{editing?: true, focus: :details},
        editor_field: :tag_editor,
        blurred_field: :tag_editor
      } ->
        Scenic.Scene.put_child(scene, :tag_editor, :focus)

        state = %{
          state
          | blurred_field: nil,
            # What was typed, so a press on the band's empty space keeps the
            # query; after a pick it is "" (QA B-374).
            tag_query: state.tag_text,
            tag_scroll: scroll,
            tag_highlight: nil
        }

        {:noreply, rerender(scene, state)}

      _state ->
        {:noreply, scene}
    end
  end

  def handle_info(:focus_title, %{assigns: %{state: %{view: %{editing?: true}}}} = scene),
    do: {:noreply, focus_title(scene)}

  def handle_info(:focus_title, scene), do: {:noreply, scene}

  def handle_info(
        {:restore_edit_draft, %{uuid: uuid, editing?: true} = carry},
        %{assigns: %{state: %{view: %{editing?: true, selected_uuid: uuid}}}} = scene
      ),
      do: {:noreply, put_carry(scene, carry)}

  def handle_info({:restore_edit_draft, _none_or_gone}, scene), do: {:noreply, scene}

  def handle_info(:focus_editor, %{assigns: %{state: %{view: %{editing?: true}}}} = scene),
    do: {:noreply, focus_editor(scene)}

  def handle_info(:focus_editor, scene), do: {:noreply, scene}

  def handle_info(:pointer_settled, scene),
    do: {:noreply, assign(scene, state: %{scene.assigns.state | pointer_guard?: false})}

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # ── messages ──────────────────────────────────────────────────────────────

  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  # The workspace's root passes on its host's `keys?` (Merlinex M-142).
  @impl Scenic.Scene
  def handle_put({:host_keys, host_keys?}, scene) do
    state = scene.assigns.state

    if host_keys? != state.host_keys? and wants_keys?(state.view) do
      if host_keys?,
        do: request_input(scene, [:key]),
        else: unrequest_input(scene, [:key])
    end

    # The fields read the keyboard themselves: while the host's overlay is
    # up they take no key, character or press (the shared field's
    # `overlay_open`), and the one that was focused keeps its focus for
    # when it goes, so Ctrl+S still saves after an Escape closed it.
    if host_keys? != state.host_keys? do
      for field <- @editor_fields ++ @pane_field_ids,
          do: Scenic.Scene.put_child(scene, field, {:set_overlay_open, not host_keys?})
    end

    # The press that opened the host's menu blurred the field typed in: the
    # keyboard goes back to it, as after TodoMe's own menu (QA B-152).
    if host_keys? and not state.host_keys?,
      do: Process.send_after(self(), :open_held, @keep_typing_ms)

    {:noreply, assign(scene, state: %{state | host_keys?: host_keys?})}
  end

  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size,
      do: {:noreply, assign(scene, state: state)},
      else: {:noreply, rerender(scene, state)}
  end

  # The root's `:focus` can arrive before a queued build has made the
  # fields, and a `put_child` to a field not yet built is lost (QA B-117).
  # It goes back to the field that last had the keyboard: a menu, list or
  # confirm closing is no reason to move the caret (QA B-152). Opening the
  # editor resets that field to the title.
  def handle_put(:focus, scene) do
    cond do
      not scene.assigns.state.view.editing? ->
        {:noreply, scene}

      scene.assigns[:render_queued?] ->
        send(self(), :focus_editor)
        {:noreply, scene}

      true ->
        {:noreply, focus_editor(scene)}
    end
  end

  # The press on a menu row reaches the field under it after the menu has
  # closed, so the guard outlasts the menu by a moment (QA B-152).
  #
  # The press on ⋯ blurs the field typed in, which releases the focus to
  # `:list`, so the field is remembered here, whichever lands first: the
  # store still naming it, or its blur just now (T-181).
  def handle_put(:menu_opened, scene) do
    state = scene.assigns.state

    {:noreply,
     assign(scene, state: %{state | pointer_guard?: true}, menu_field: menu_field(scene))}
  end

  # Closed with nothing sent elsewhere: the field it took the keyboard from
  # has it back, empty or not (shell spec §4, T-181), once the blur has
  # landed. The field stays remembered for a Day / Night carry.
  def handle_put({:menu_closed, :give_back}, scene) do
    Process.send_after(self(), :pointer_settled, 150)

    case scene.assigns[:menu_field] do
      nil ->
        {:noreply, scene}

      field ->
        Process.send_after(self(), :open_held, @keep_typing_ms)
        {:noreply, assign(scene, state: %{scene.assigns.state | return_field: field})}
    end
  end

  # A row that may open a dialog, or a press on the band that may land on
  # nothing: the field stays remembered a moment, for the dialog's close or
  # the press's give-back (T-182, T-183).
  def handle_put({:menu_closed, how}, scene) when how in [:row, :band] do
    Process.send_after(self(), :pointer_settled, 150)

    {:noreply, assign(scene, menu_closed_at: System.monotonic_time(:millisecond))}
  end

  def handle_put({:menu_closed, _how}, scene) do
    Process.send_after(self(), :pointer_settled, 150)
    {:noreply, assign(scene, menu_field: nil)}
  end

  def handle_put(:blur, scene) do
    Scenic.Scene.put_child(scene, :title_editor, :blur)
    Scenic.Scene.put_child(scene, :description_editor, :blur)
    Scenic.Scene.put_child(scene, :tag_editor, :blur)
    {:noreply, scene}
  end

  # Separate from `:blur`: focus moving from the editor to the subtask field
  # blurs `:details`, and that must not take the keyboard straight back off
  # the field that just gained it.
  def handle_put(:blur_subtask, scene) do
    Scenic.Scene.put_child(scene, :subtask_field, :blur)
    {:noreply, scene}
  end

  def handle_put(:blur_parent_pick, scene) do
    Scenic.Scene.put_child(scene, :parent_pick_field, :blur)
    {:noreply, scene}
  end

  def handle_put(:blur_blocker_pick, scene) do
    Scenic.Scene.put_child(scene, :blocker_pick_field, :blur)
    {:noreply, scene}
  end

  # A theme switch rebuilds this pane from nothing (T-177 part 2): the text
  # typed into its fields goes to the root first and comes back here, so a
  # switch changes colour only (shell spec §4). Only under the TODO it was
  # typed under, and the editor's only while the editor is still open. Each
  # field gets its text by a put, which echoes `{:text_changed, …}` back, so
  # the state and `pane_unsaved?` follow by the same handlers as typing. The
  # fields' undo history does not come with it.
  def handle_put({:theme_carry, %{uuid: uuid} = carry}, scene) do
    if scene.assigns.state.view[:selected_uuid] == uuid,
      do: {:noreply, put_carry(scene, carry)},
      else: {:noreply, scene}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  # A layout change (a view switch) also reaches this pane as Scenic's update
  # of its frame data, whose default is to run `init/3` again: the draft
  # went back to the stored TODO while the fields still showed the typing,
  # and Save then saved nothing (QA B-153).
  @impl Scenic.Scene
  def handle_update(%{frame: frame} = data, _opts, scene) do
    {:noreply, scene} = handle_put({:host_keys, Map.get(data, :keys?, true)}, scene)
    handle_put({:update_frame, frame}, scene)
  end

  @impl GenServer
  def handle_call(:theme_carry, _from, scene), do: {:reply, carry(scene), scene}

  # Everything the pane holds for the open TODO that a new pane needs to
  # carry on: a Day / Night switch puts it back, and so does an Edit opened
  # again after the app died (`EditDraftStore`, Merlinex M-662).
  defp carry(scene) do
    state = scene.assigns.state

    if is_binary(state.view[:selected_uuid]) do
      %{
        uuid: state.view.selected_uuid,
        editing?: state.view.editing?,
        draft: state.draft,
        base: state.edit_base,
        tag_text: state.tag_text,
        subtask_text: state.subtask_text,
        parent_query: state.parent_query,
        blocker_query: state.blocker_query,
        focus: carried_focus(scene),
        editor_field: state.editor_field,
        description_caret: FieldText.caret(scene, :description_editor)
      }
    end
  end

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # An open Due/Planned calendar can cover subtask rows and, in a short
  # window, Complete/Edit/Delete. It captures the pointer while open, so a
  # press on it never reaches these (QA B-045; contrib e4534ee).
  @impl Scenic.Scene
  # Just after a pick every press arrives captured: see `Dropdown.hold_after_pick/2`.
  def handle_input(
        {:cursor_button, press},
        _context,
        %{assigns: %{pick_hold: {_, _}, state: %{open_dropdown: nil}}} = scene
      ),
      do: {:noreply, Dropdown.held_press(scene, press)}

  # The press blurred the field typed in, which gets the keyboard back
  # (QA B-202). The chips after it slide left, so a double-click's second
  # press removed the next label too (QA B-324): the pointer is held there
  # for the rest of the double-click.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:tag_remove, tag}, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    state = scene.assigns.state
    draft = %{state.draft | tags: TagEditor.remove(state.draft.tags, tag)}

    {:noreply,
     scene
     |> rerender(%{state | draft: draft})
     |> report_unsaved()
     |> Dropdown.hold_after_pick(coords)}
  end

  # The press is outside the Tags field, which blurs it: once that blur has
  # landed the field gets the keyboard back, as after Enter (QA B-143).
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

  # A ×'s press redraws its line and the next name slides under the
  # pointer, so a double-click's second press removed that link too (QA
  # B-323). The pointer is held there for the rest of the double-click.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        {:blocker_remove, _uuid} = id,
        scene
      ) do
    {:noreply, scene} = press(id, scene)
    {:noreply, Dropdown.hold_after_pick(scene, coords)}
  end

  # A check whose subtask has open subtasks opens the complete confirm, and
  # in a 1280×800 frame its Just this one lies over these checks: the second
  # press answered a question nobody had seen (QA B-326). Held the same way.
  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        {:subtask_check, _uuid} = id,
        scene
      ) do
    {:noreply, scene} = press(id, scene)
    {:noreply, Dropdown.hold_after_pick(scene, coords)}
  end

  # A pick drops its candidate box, and under 1060 px wide "+ blocked by…"'s
  # box lies over History's "+ N earlier": the second press paged History
  # back over the line saying the link was made (QA B-327). Held the same way.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, id, scene)
      when id in @blocker_pick_ids or id in @parent_pick_ids do
    {:noreply, scene} = press(id, scene)
    {:noreply, scene |> box_pressed() |> Dropdown.hold_after_pick(coords)}
  end

  # A press that opens another TODO redraws the whole pane under the
  # pointer: a "Blocks" name's second press removed, with the new pane's
  # "Blocked by" ×, the link it had just followed (QA B-328). Held the same way.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, id, scene)
      when id == :open_parent or
             (is_tuple(id) and tuple_size(id) == 2 and
                elem(id, 0) in [
                  :subtask_open,
                  :description_link,
                  :linked_from,
                  :blocker_open,
                  :blocks_open
                ]) do
    {:noreply, scene} = press(id, scene)
    {:noreply, Dropdown.hold_after_pick(scene, coords)}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in [
             :edit_todo,
             :complete_todo,
             :delete_todo,
             :open_parent,
             :detach_parent,
             :new_subtask,
             :parent_pick_box,
             :blocker_pick_box,
             :link_pick_box,
             :subtask_more,
             :subtask_less,
             :history_earlier,
             :history_newer
           ] or
             (is_tuple(id) and tuple_size(id) == 2 and
                elem(id, 0) in [
                  :subtask_check,
                  :subtask_open,
                  :description_link,
                  :linked_from,
                  :blocker_open,
                  :blocker_remove,
                  :blocks_open
                ]) or id in @parent_pick_ids or id in @blocker_pick_ids or id in @link_pick_ids,
      do: press(id, scene)

  # Status and priority are primitives this pane drew, so they arrive as input
  # on an id rather than as a widget event. Nothing casts `{:focus, _}` here
  # any more and nothing can die of an input clause it does not have.
  # Save and Cancel close the editor under the pointer, and in a 1280-wide
  # window "+ blocked by…" lies under both: the second press of a
  # double-click took the keyboard there (QA B-333). Held the same way.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :save_todo, scene),
    do: {:noreply, scene |> save(:click) |> Dropdown.hold_after_pick(coords)}

  # A press no control took, the fields included: TextField draws nothing
  # pressable, so a press on one lands here too. Whether a field took it is
  # only known once its `focus_gained` has landed (QA B-125). The tag
  # chips' "+N more" is part of the panel (QA B-218).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in [:editor_panel, :tag_more] do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  # The band's own "+N more" / "↑ top" pill scrolls it, by whole rows, to
  # its end and back: the editor's band ignores the wheel, so this is the
  # mouse's way down it (T-131 A2b). The press blurs Tags, which closes the
  # band (its scroll kept), so the band opens again where the pill took it.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :tag_band_more, scene) do
    state = scene.assigns.state
    shown = %{state | tag_query: state.tag_text}

    case is_map(state.draft) &&
           TagEditor.more_press(shown, state.draft.tags, editor_tag_geometry(state)) do
      scroll when is_integer(scroll) ->
        Process.send_after(self(), {:keep_tag_typing, scroll}, @keep_typing_ms)
        {:noreply, rerender(scene, %{state | tag_scroll: scroll})}

      _no_pill ->
        Process.send_after(self(), :keep_tag_typing, @keep_typing_ms)
        {:noreply, scene}
    end
  end

  # The band's empty space is part of the band, not a request to stop
  # typing: Tags gets the keyboard and the band back (QA B-374).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :tag_band, scene) do
    Process.send_after(self(), :keep_tag_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, :cancel_edit, scene) do
    cancel_or_ask(scene.assigns.state)
    {:noreply, Dropdown.hold_after_pick(scene, coords)}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :close_details, scene) do
    ViewStore.close_details()
    {:noreply, scene}
  end

  # Captured-input dropdowns, exactly as in `ToolsBar` — see `Dropdown`'s
  # moduledoc for the model.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, id, scene)
      when id in [:status_select, :priority_select] do
    {:noreply, open_dropdown(scene, id)}
  end

  def handle_input(
        {:cursor_button, {:btn_left, 1, _mods, coords}},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = scene.assigns.state

    case current_todo(state) do
      nil ->
        {:noreply, close_dropdown(scene)}

      todo ->
        opts = dropdown_opts(state, open, todo)
        other = other_control_at(state, todo, coords)

        cond do
          index = Dropdown.option_at(opts, coords) ->
            items = Keyword.fetch!(opts, :items)
            apply_choice(open, todo, Dropdown.value_at(items, index), state.todos.all)
            {:noreply, scene |> close_dropdown() |> Dropdown.hold_after_pick(coords)}

          Dropdown.over_control?(opts, coords) ->
            {:noreply, close_dropdown(scene)}

          other != nil ->
            {:noreply, scene |> close_dropdown() |> open_dropdown(other)}

          true ->
            {:noreply, close_dropdown(scene)}
        end
    end
  end

  def handle_input(
        {:cursor_pos, coords},
        _context,
        %{assigns: %{state: %{open_dropdown: open}}} = scene
      )
      when not is_nil(open) do
    state = scene.assigns.state

    hover =
      case current_todo(state) do
        nil -> nil
        todo -> Dropdown.option_at(dropdown_opts(state, open, todo), coords)
      end

    if hover == state.hover,
      do: {:noreply, scene},
      else: {:noreply, rerender(scene, %{state | hover: hover})}
  end

  # While a list is open the keyboard is captured with the pointer, so Esc
  # closes the list and does nothing else; it used to reach the root as
  # Back and close the details pane under a list that stayed open (B-012).
  # A key already on its way when the host took the keyboard away.
  def handle_input({:key, _key_input}, _context, %{assigns: %{state: %{host_keys?: false}}} = scene),
    do: {:noreply, scene}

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
    scene = close_dropdown(scene)
    if key != :key_esc, do: Scenic.ViewPort.Input.send(scene.viewport, {:key, key_input})
    {:noreply, scene}
  end

  # The editor unwinds its own Esc; the root leaves it alone. With labels
  # showing under the Tags field it closes only them, as Esc closes only an
  # open list (U-003); the next Esc cancels the edit (QA B-139). A confirm
  # over the editor owns the keyboard (QA B-106), and so does the search
  # bar: its Esc shut the editor and threw the draft away (QA B-271).
  def handle_input(
        {:key, {:key_esc, 1, _mods}},
        _context,
        %{assigns: %{state: %{view: %{editing?: true} = view} = state}} = scene
      ) do
    cond do
      Map.get(view, :dialog) || view.focus == :search ->
        {:noreply, scene}

      # The `[[` picker closes alone; typing opens it again (QA B-075).
      live_link_query(state) != nil ->
        {:noreply, rerender(scene, %{state | link_query: nil})}

      is_map(state.draft) and TagEditor.suggestions(state, state.draft.tags) != [] ->
        {:noreply, rerender(scene, %{state | tag_query: nil, tag_scroll: 0, tag_highlight: nil})}

      true ->
        cancel_or_ask(state)
        {:noreply, scene}
    end
  end

  # Down and Up walk the `[[` picker's rows while it offers some, and Enter
  # then picks the lit one (QA B-075). The description hears the same key
  # and moves its caret, which is put back at the end of the `[[query`.
  def handle_input(
        {:key, {key, action, mods}},
        _context,
        %{
          assigns: %{
            state: %{view: %{editing?: true} = view, editor_field: :description_editor} = state
          }
        } = scene
      )
      when key in [:key_down, :key_up] and action in [1, 2] do
    with nil <- Map.get(view, :dialog),
         false <- Enum.any?([:shift, :ctrl, :alt], &(&1 in List.wrap(mods))),
         %{to: caret} = found <- live_link_query(state),
         %Memelex.TidBit{} = todo <- current_todo(state),
         [_ | _] = rows <- link_rows(state, todo, found) do
      step = if key == :key_down, do: 1, else: -1
      last = length(rows) - 1
      highlight = (min(state.link_highlight, last) + step) |> max(0) |> min(last)

      scene =
        if highlight == state.link_highlight,
          do: scene,
          else: rerender(scene, %{state | link_highlight: highlight})

      Scenic.Scene.put_child(scene, :description_editor, {:action, {:set_cursor, caret}})
      {:noreply, scene}
    else
      _no -> {:noreply, scene}
    end
  end

  # Down and Up walk the label band while the tag field has the keyboard,
  # as in the New TODO dialog (QA B-020, B-068). Down with the band hidden
  # by Esc shows it again on what is typed, as any autocomplete list does
  # (QA B-145).
  def handle_input(
        {:key, {key, action, _mods}},
        _context,
        %{assigns: %{state: %{view: %{editing?: true}, editor_field: :tag_editor} = state}} =
          scene
      )
      when key in [:key_down, :key_up] and action in [1, 2] do
    step = if key == :key_down, do: 1, else: -1

    shown =
      if step > 0 and state.tag_query == nil and state.blurred_field != :tag_editor,
        do: %{state | tag_query: state.tag_text, tag_scroll: 0, tag_highlight: nil},
        else: state

    moved = TagEditor.move_highlight(shown, shown.draft.tags, editor_tag_geometry(shown), step)
    {:noreply, if(moved == state, do: scene, else: rerender(scene, moved))}
  end

  # Tab and Shift+Tab walk the editor's fields (QA B-032). Only the
  # press: a held Tab would otherwise flicker between them at the repeat
  # rate. The focused field hears the same key and ignores it in `:direct`
  # mode (a plain Tab only raises `tab_pressed`, which is halted below; the
  # Description's Shift+Tab is off by `shift_tab_unindents: false`).
  # A confirm over the editor owns the keyboard: a Tab walked the fields
  # behind it, and the Tags field then took the confirm's Esc as Cancel,
  # draft and all (QA B-106).
  def handle_input(
        {:key, {:key_tab, 1, mods}},
        _context,
        %{assigns: %{state: %{view: %{editing?: true} = view}}} = scene
      ) do
    if Map.get(view, :dialog) do
      {:noreply, scene}
    else
      direction = if :shift in List.wrap(mods), do: -1, else: 1
      {:noreply, move_editor_focus(scene, direction)}
    end
  end

  # Ctrl+Z and Ctrl+Shift+Z undo and redo in the field that has the
  # keyboard. The field keeps an undo stack in `:direct` mode but binds the
  # keys only when `:store_backed`; `{:action, _}` is its own host API (QA
  # B-160). Not behind a confirm, which owns the keyboard (QA B-106).
  # This clause stays, and the pane's fields are opened without contrib's
  # `undo_keys`: it is what keeps undo off behind a confirm, after a blur
  # and outside the editor (T-75). With both, one press would undo twice.
  def handle_input(
        {:key, {:key_z, 1, mods}},
        _context,
        %{assigns: %{state: %{view: %{editing?: true} = view, blurred_field: nil} = state}} =
          scene
      )
      when mods in [[:ctrl], [:ctrl, :shift], [:shift, :ctrl]] do
    unless Map.get(view, :dialog) do
      action = if :shift in mods, do: :redo, else: :undo
      Scenic.Scene.put_child(scene, state.editor_field, {:action, action})
    end

    {:noreply, scene}
  end

  # Likewise in the subtask and make-subtask-of fields, whose
  # `text_changed` then updates the draft as typing does (QA B-228).
  # Stays for the same reason as the clause above (T-75).
  def handle_input(
        {:key, {:key_z, 1, mods}},
        _context,
        %{assigns: %{state: %{view: %{editing?: false, focus: focus} = view}}} = scene
      )
      when focus in [:subtask, :parent_pick, :blocker_pick] and
             mods in [[:ctrl], [:ctrl, :shift], [:shift, :ctrl]] do
    unless Map.get(view, :dialog) do
      action = if :shift in mods, do: :redo, else: :undo

      field =
        case focus do
          :subtask -> :subtask_field
          :parent_pick -> :parent_pick_field
          :blocker_pick -> :blocker_pick_field
        end

      Scenic.Scene.put_child(scene, field, {:action, action})
    end

    {:noreply, scene}
  end

  # Scenic's wheel is positive-up: up shows earlier children, a row per
  # notch as the list and the board scale by `dy` (a fraction still moves
  # one). Not under an open list or a confirm, which own the pointer (QA
  # B-107).
  def handle_input(
        {:cursor_scroll, {{_dx, dy}, _coords}},
        :subtask_wheel,
        %{assigns: %{state: %{open_dropdown: nil, view: view}}} = scene
      )
      when dy != 0 do
    if Map.get(view, :dialog),
      do: {:noreply, scene},
      else: {:noreply, page_subtasks(scene, wheel_rows(dy))}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # A press on a candidate box drawn over a text field is the box's, but
  # contrib's TextField hears it too and focuses (QA B-344: "+ add a
  # subtask…"; B-346: "↳ make subtask of…" at 1280×700). The field's
  # `focus_gained` and the box's press arrive in either order, so while the
  # box is up the field is blurred and waits for the press to land; it gets
  # the keyboard only if the box wasn't pressed. Refusing it outright
  # refused a press on the field beside the box, and its typing went to
  # "+ blocked by…" (QA B-346).
  defp focus_unless_under_box(scene, field, focus) do
    if under_blocker_box?(scene) do
      Scenic.Scene.put_child(scene, field, :blur)
      at = System.monotonic_time(:millisecond)
      Process.send_after(self(), {:settle_field_press, field, focus, at}, @keep_typing_ms)
      {:halt, assign(scene, settling: {:pending, focus, at}, held_while_settling: false)}
    else
      ViewStore.set_focus(focus)
      # The capture follows the focus; see the editor fields' clauses below.
      Scenic.Scene.put_child(scene, field, :focus)
      {:halt, scene}
    end
  end

  # The press being settled also hit the root's background, whose
  # keep-typing schedules `:open_held` beside the settle. That reads this
  # pane's snapshot, which still says `:list` until the settle's focus is
  # published, and gave "+ blocked by…" the keyboard whenever it ran second
  # (QA B-407). The settle decides; the bound only stops a lost snapshot
  # from holding every later open back.
  defp settled_by(%{assigns: %{settling: {:granted, focus, _at}}} = scene, %{focus: focus}),
    do: assign(scene, settling: nil)

  defp settled_by(scene, _view), do: scene

  defp settling_press?(scene) do
    case scene.assigns[:settling] do
      {_phase, _focus, at} -> System.monotonic_time(:millisecond) - at <= 2_000
      nil -> false
    end
  end

  defp box_pressed(scene), do: assign(scene, box_pressed_at: System.monotonic_time(:millisecond))

  # The box is up, or its pick is still held (`Dropdown.hold_after_pick/2`):
  # the field's `focus_gained` and the row's press arrive in either order.
  defp under_blocker_box?(scene) do
    state = scene.assigns.state

    scene.assigns[:pick_hold] != nil or
      case current_todo(state) do
        %Memelex.TidBit{} = todo -> blocker_choices(state, todo) != nil
        nil -> false
      end
  end

  # A refused Save's "Title can't be blank" was about the edit thrown away
  # here, so it goes with it (QA B-293).
  # A changed draft is not thrown away by one key: Esc and Cancel ask
  # first, Keep editing focused (Merlinex M-432, Q-028). An unchanged one
  # closes at once, as before.
  defp cancel_or_ask(state) do
    if edited?(state), do: ViewStore.ask_discard_edit(), else: cancel_edit()
  end

  defp cancel_edit do
    ViewStore.set_editing(false)
    TodoStore.dismiss_error()
  end

  defp wheel_rows(dy) do
    case -round(dy) do
      0 when dy > 0 -> -1
      0 -> 1
      rows -> rows
    end
  end

  defp move_editor_focus(scene, direction) do
    current = scene.assigns.state.editor_field
    index = Enum.find_index(@editor_fields, &(&1 == current)) || 0
    count = length(@editor_fields)
    next = Enum.at(@editor_fields, rem(index + direction + count, count))

    Scenic.Scene.put_child(scene, current, :blur)
    Scenic.Scene.put_child(scene, next, :focus)

    # `put_child` focus and blur emit no events: open or close the band here,
    # on whatever the field still holds (QA B-146).
    state = %{scene.assigns.state | editor_field: next, blurred_field: nil}
    tag_query = if next == :tag_editor, do: state.tag_text, else: nil

    if tag_query == state.tag_query and
         live_link_query(state) == live_link_query(scene.assigns.state),
       do: assign(scene, state: state),
       else: rerender(scene, %{state | tag_query: tag_query, tag_scroll: 0, tag_highlight: nil})
  end

  defp open_dropdown(scene, id) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button, :key])
    rerender(scene, %{scene.assigns.state | open_dropdown: id, hover: nil})
  end

  # The press that opened the list blurred a half-typed subtask's field:
  # it gets the keyboard back, or once the confirm a Done opened has gone
  # (QA B-230).
  defp close_dropdown(scene) do
    :ok = release_input(scene)
    Process.send_after(self(), :open_held, @keep_typing_ms)
    rerender(scene, %{scene.assigns.state | open_dropdown: nil, hover: nil})
  end

  defp other_control_at(state, todo, coords) do
    Enum.find([:status_select, :priority_select], fn id ->
      id != state.open_dropdown and
        Dropdown.over_control?(dropdown_opts(state, id, todo), coords)
    end)
  end

  # nil is a real choice here: "Untriaged" and "No priority" (B-049).
  # Done on a parent with open subtasks asks first (QA Q-023).
  defp apply_choice(:status_select, todo, value, all),
    do: Commands.run(Commands.set_status(all, todo.uuid, value))

  # Re-picking the priority already held writes nothing: an off-ladder 0
  # (B-134) is listed, but the store only takes nil or 1 and up.
  defp apply_choice(:priority_select, todo, value, _all) do
    if value != Query.int_priority(todo), do: TodoStore.set_priority(todo.uuid, value)
  end

  # Empties a one-line field. Contrib's text put keeps the horizontal scroll a
  # long text left, so the field's hint, drawn at the start of the scrolled
  # text, sat off its left edge until the next key (QA B-244; "make subtask
  # of…" and Tags, QA B-252). An empty
  # settings put recomputes the content size, which clamps the scroll to 0.
  # Contrib's text put keeps the old selection, and drawing a selection
  # past the end of "" crashed the field for the rest of the session: any
  # Enter with text selected (QA B-360). The caret move clears it first.
  defp clear_field(scene, id) do
    Scenic.Scene.put_child(scene, id, {:action, {:set_cursor, {1, 1}}})
    Scenic.Scene.put_child(scene, id, "")
    Scenic.Scene.put_child(scene, id, {:update_settings, %{}})
  end

  # Empties a field whose text was just taken (a tag chip, a picked parent
  # or blocker, a filed subtask, a TODO no longer open), and forgets its history with it: otherwise Ctrl+Z in the
  # empty field walked back into the taken text, and Save, which takes a
  # half-typed tag, stored the fragment (T-89, QA F-022). The pane's own
  # Ctrl+Z clauses send `{:action, :undo}` to the same history.
  # The open TODO gone (a Delete here, or one made elsewhere) while one of
  # its own fields has the keyboard: the field lets go, and the list takes
  # the keys, as after a Delete made without touching the field (QA F-275).
  defp let_go_if_closed(scene, %{selected_uuid: nil, focus: focus}) when focus in @pane_fields do
    Scenic.Scene.put_child(scene, Keyword.fetch!(@pane_field_ids, focus), :blur)
    ViewStore.release_focus(focus)
  end

  defp let_go_if_closed(_scene, _view), do: :ok

  defp take_field(scene, id) do
    clear_field(scene, id)
    Scenic.Scene.put_child(scene, id, {:action, :clear_history})
  end

  @impl Scenic.Scene
  def handle_event({:enter_pressed, :subtask_field, text}, _from, scene) do
    title = String.trim(text)
    # Not just trimmed: a lone zero-width space is blank too (QA B-226).
    blank? = Validate.blank?(text)

    case current_todo(scene.assigns.state) do
      %Memelex.TidBit{} = todo when not blank? ->
        TodoStore.add_subtask(todo.uuid, text)
        # Taken, not just emptied: Ctrl+Z walked back into the filed title
        # and Enter filed it a second time (T-100, QA F-026).
        take_field(scene, :subtask_field)
        # Brought into the window of rows when it arrives (QA B-053).
        state = %{scene.assigns.state | subtask_reveal: title, subtask_text: ""}
        {:halt, scene |> assign(state: state) |> report_unsaved()}

      _no_todo_or_blank ->
        {:halt, scene}
    end
  end

  # Enter takes the first TODO "make subtask of…" lists (QA Q-025 piece c).
  def handle_event({:enter_pressed, :parent_pick_field, _text}, _from, scene) do
    state = scene.assigns.state

    case current_todo(state) && parent_choices(state, current_todo(state)) do
      [first | _rest] -> {:halt, pick_parent(scene, first.uuid)}
      _none -> {:halt, scene}
    end
  end

  # Enter takes the first TODO "+ blocked by…" lists (QA B-275 piece 3b).
  def handle_event({:enter_pressed, :blocker_pick_field, _text}, _from, scene) do
    state = scene.assigns.state

    case current_todo(state) && blocker_choices(state, current_todo(state)) do
      [first | _rest] -> {:halt, pick_blocker(scene, first.uuid)}
      _none -> {:halt, scene}
    end
  end

  def handle_event({:text_changed, :blocker_pick_field, text}, _from, scene) do
    flat = one_line(scene, :blocker_pick_field, text)
    {:halt, rerender(scene, %{scene.assigns.state | blocker_query: flat})}
  end

  def handle_event({:focus_gained, :blocker_pick_field}, _from, scene) do
    ViewStore.set_focus(:blocker_pick)
    Scenic.Scene.put_child(scene, :blocker_pick_field, :focus)
    {:halt, scene}
  end

  def handle_event({:focus_lost, :blocker_pick_field}, _from, scene) do
    ViewStore.release_focus(:blocker_pick)
    Scenic.Scene.put_child(scene, :blocker_pick_field, :blur)
    {:halt, field_lost(scene, :blocker_pick)}
  end

  # Pasted lines become one, as the search bar's do: kept, the one-line
  # field drew them over each other (QA B-197). Put with its caret scrolled
  # into view: a plain put left a long query showing its start (QA B-253).
  def handle_event({:text_changed, :parent_pick_field, text}, _from, scene) do
    flat = one_line(scene, :parent_pick_field, text)
    {:halt, rerender(scene, %{scene.assigns.state | parent_query: flat})}
  end

  # A focus of its own: the status bar's hint is chosen by focus, and this
  # field's Enter and Esc are not New subtask…'s (QA B-196).
  def handle_event({:focus_gained, :parent_pick_field}, _from, scene),
    do: focus_unless_under_box(scene, :parent_pick_field, :parent_pick)

  def handle_event({:focus_lost, :parent_pick_field}, _from, scene) do
    ViewStore.release_focus(:parent_pick)
    Scenic.Scene.put_child(scene, :parent_pick_field, :blur)
    {:halt, field_lost(scene, :parent_pick)}
  end

  # Pasted lines become one, as in "make subtask of…": kept, the one-line
  # field drew them over each other until Enter joined them (QA B-254). A
  # pasted tab is a space (QA B-442).
  def handle_event({:text_changed, :subtask_field, text}, _from, scene) do
    flat = one_line(scene, :subtask_field, text)
    state = %{scene.assigns.state | subtask_text: flat}
    {:halt, scene |> assign(state: state) |> report_unsaved()}
  end

  # The store must know a field has the keyboard, or the keymap treats every
  # letter typed here as a list command (QA B-007).
  #
  # Under about 1060 px wide the "+ blocked by…" box reaches up over this
  # field, and contrib's TextField hears every press inside its own bounds,
  # drawn over or not: a pick there also took the keyboard, and the next `j`
  # was typed into the field (QA B-344). The press was the box's, so the
  # field gives the focus straight back.
  def handle_event({:focus_gained, :subtask_field}, _from, scene),
    do: focus_unless_under_box(scene, :subtask_field, :subtask)

  def handle_event({:focus_lost, :subtask_field}, _from, scene) do
    ViewStore.release_focus(:subtask)
    Scenic.Scene.put_child(scene, :subtask_field, :blur)
    {:halt, field_lost(scene, :subtask)}
  end

  # A pick or Clear closes the calendar, and a double-click's second press
  # met what it had covered: at 1280×700 a last-row day lay over "New
  # subtask…", which opened the dialog (QA B-336). The event carries no
  # point, so the whole calendar is held for the rest of the double-click.
  def handle_event({:date_selected, :due_date, date}, _from, scene) do
    with_todo(hold_calendar(scene, :due_date), &TodoStore.set_due_date(&1.uuid, date))
  end

  def handle_event({:date_cleared, :due_date}, _from, scene) do
    with_todo(hold_calendar(scene, :due_date), &TodoStore.set_due_date(&1.uuid, nil))
  end

  def handle_event({:date_selected, :planned_date, date}, _from, scene) do
    with_todo(hold_calendar(scene, :planned_date), &TodoStore.set_planned_date(&1.uuid, date))
  end

  def handle_event({:date_cleared, :planned_date}, _from, scene) do
    with_todo(hold_calendar(scene, :planned_date), &TodoStore.set_planned_date(&1.uuid, nil))
  end

  # ── the editor ────────────────────────────────────────────────────────────

  # ScenicWidgets.TextField reports {:text_changed, id, text}; Scenic's own
  # text_field reports {:value_changed, ...}. Pass 1 mixed the two and dropped
  # every title edit (D4b), so both are matched and only this widget is used.
  def handle_event({:text_changed, :title_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :title, one_line(scene, :title_editor, text))}

  def handle_event({:value_changed, :title_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :title, text)}

  # A `[[` before the caret opens the link picker under the description; the
  # caret is asked for, since no event carries it (QA B-075 piece 3). Enter
  # with the picker offering a TODO picks the lit row (the first, until Down
  # moves it): the field reports it as a newline at the caret, which the
  # pick replaces.
  def handle_event({:text_changed, :description_editor, text}, _from, scene) do
    text = untabbed_description(scene, text)

    case enter_on_link(scene.assigns.state, text) do
      {found, choice} ->
        {:halt, pick_link(scene, found, choice)}

      nil ->
        scene = put_draft(scene, :description, text)
        state = scene.assigns.state

        link_query =
          case Links.open_query(text, FieldText.caret(scene, :description_editor)) do
            nil -> nil
            found -> Map.put(found, :text, text)
          end

        if link_query == state.link_query,
          do: {:halt, scene},
          else: {:halt, rerender(scene, %{state | link_query: link_query, link_highlight: 0})}
    end
  end

  def handle_event({:value_changed, :description_editor, text}, _from, scene),
    do: {:halt, put_draft(scene, :description, text)}

  # A cut reports only the text it took: keep what the field kept (QA B-114).
  # The foot fields too: a query cut to nothing kept its candidates for
  # Enter, and a cut subtask draft still held the pane (QA B-371).
  def handle_event({:clipboard_cut, id, _cut}, from, scene)
      when id in [
             :title_editor,
             :description_editor,
             :tag_editor,
             :subtask_field,
             :parent_pick_field,
             :blocker_pick_field
           ] do
    case FieldText.of(scene, id) do
      nil -> {:halt, scene}
      text -> handle_event({:text_changed, id, text}, from, scene)
    end
  end

  def handle_event({:save_requested, _id, _text}, _from, scene), do: {:halt, save(scene)}

  # The tag field: what it holds is kept for Save (QA B-018); only a field
  # with the keyboard narrows the band, so programmatic clears don't open it.
  # Typing after an Esc closed the band opens it again, as in the dialog
  # (QA B-140), and so does a click in the field, which echoes the text it
  # holds (QA B-145). The one write while it has the keyboard, `add_tag/2`,
  # opens the band itself.
  def handle_event({:text_changed, :tag_editor, text}, _from, scene) do
    text = one_line(scene, :tag_editor, text)
    state = %{scene.assigns.state | tag_text: text}

    typing? = state.editor_field == :tag_editor and state.blurred_field != :tag_editor

    scene =
      if typing?,
        do: rerender(scene, %{state | tag_query: text, tag_scroll: 0, tag_highlight: nil}),
        else: assign(scene, state: state)

    {:halt, report_unsaved(scene)}
  end

  def handle_event({:enter_pressed, :tag_editor, text}, _from, scene) do
    state = scene.assigns.state
    {:halt, add_tag(scene, TagEditor.highlighted(state, state.draft.tags) || text)}
  end

  # Clicking into the empty field offers the whole vocabulary; into one
  # still holding a half-typed label, the labels that match it (QA B-146).
  def handle_event({:focus_gained, :tag_editor}, _from, scene) do
    Scenic.Scene.put_child(scene, :tag_editor, :focus)
    claim_details_focus(scene.assigns.state.view)

    state = %{
      scene.assigns.state
      | editor_field: :tag_editor,
        blurred_field: nil,
        tag_query: scene.assigns.state.tag_text,
        tag_scroll: 0,
        tag_highlight: nil
    }

    {:halt, rerender(scene, state)}
  end

  # The scroll is kept while the band is shut (every route that opens it
  # again sets its own): a press on the band's "+N more" pill blurs Tags
  # first, and it scrolls on from there (T-131 A2b).
  def handle_event({:focus_lost, :tag_editor}, _from, scene) do
    Scenic.Scene.put_child(scene, :tag_editor, :blur)

    state = %{
      scene.assigns.state
      | blurred_field: :tag_editor,
        tag_query: nil,
        tag_highlight: nil
    }

    scene = rerender(scene, state)
    {:halt, if(state.refocus_title, do: focus_title(scene), else: scene)}
  end

  # The contrib TextField takes every press on screen and checks only its own
  # bounds, so a press on a dialog button drawn over the description focused
  # the description too (QA B-098). While a dialog is up, it owns the
  # pointer; so does an open menubar menu (QA B-152).
  def handle_event(
        {:focus_gained, id},
        _from,
        %{assigns: %{state: %{view: %{dialog: dialog}, pointer_guard?: guard?}}} = scene
      )
      when id in @editor_fields and (not is_nil(dialog) or guard?) do
    Scenic.Scene.put_child(scene, id, :blur)
    {:halt, scene}
  end

  # A click into a field moves focus without this pane's help; keep the Tab
  # ring's idea of where it is in step.
  def handle_event({:focus_gained, id}, _from, scene) when id in @editor_fields do
    # A click focuses a field without its taking the `:codepoint` capture,
    # and blurs one without releasing it: a stale capture then swallows all
    # typing (QA B-069). `:focus` and `:blur` keep the capture with the focus.
    Scenic.Scene.put_child(scene, id, :focus)
    claim_details_focus(scene.assigns.state.view)
    state = %{scene.assigns.state | editor_field: id, blurred_field: nil}

    if live_link_query(state) == live_link_query(scene.assigns.state),
      do: {:halt, assign(scene, state: state)},
      else: {:halt, rerender(scene, state)}
  end

  def handle_event({:focus_lost, id}, _from, scene) when id in @editor_fields do
    Scenic.Scene.put_child(scene, id, :blur)
    scene = assign(scene, state: %{scene.assigns.state | blurred_field: id})

    if scene.assigns.state.refocus_title,
      do: {:halt, focus_title(scene)},
      else: {:halt, scene}
  end

  # Esc empties "+ blocked by…" as it does "make subtask of…".
  def handle_event({:escape_pressed, :blocker_pick_field}, _from, scene) do
    clear_field(scene, :blocker_pick_field)
    Scenic.Scene.put_child(scene, :blocker_pick_field, :blur)
    {:halt, rerender(scene, %{scene.assigns.state | blocker_query: ""})}
  end

  # Esc empties "make subtask of…", as it does the dialog's field (QA B-189);
  # the keymap's Esc has already given the keyboard back to the list.
  def handle_event({:escape_pressed, :parent_pick_field}, _from, scene) do
    clear_field(scene, :parent_pick_field)
    Scenic.Scene.put_child(scene, :parent_pick_field, :blur)
    {:halt, rerender(scene, %{scene.assigns.state | parent_query: ""})}
  end

  # A focused field's Esc arrives twice: as this event and as the raw key
  # the editor requested. The raw key is the one handled (`handle_input`).
  def handle_event({:escape_pressed, _id}, _from, scene), do: {:halt, scene}

  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}

  # The root says it on the status line (QA B-119).
  def handle_event({:clipboard_error, _op, _reason} = event, _from, scene),
    do: {:cont, event, scene}

  def handle_event(_event, _from, scene), do: {:halt, scene}

  # Pasted lines become one in the editor's one-line fields: kept, the
  # field drew them over each other (QA B-257, as the parent-pick and
  # subtask fields' clauses do). The caret stays where the paste left it
  # (QA B-448).
  defp one_line(scene, id, text) do
    clean = cleaner(scene, id, text)
    FieldText.put_cleaned(scene, id, text, &(&1 |> clean.() |> Validate.one_line()))
  end

  # A lone tab added to what the field held is a held Tab's repeat: take it
  # back out. Any other tab came in a paste and separates words, so it is a
  # space, as in the New TODO dialog; kept, every view drew it as a box
  # (QA B-442, B-148). Other control characters go, and any line break is a
  # newline (QA B-443).
  defp cleaner(scene, id, text) do
    typed? = String.replace(text, "\t", "", global: false) == field_text(scene, id)
    tab = if typed?, do: "", else: " "
    &(&1 |> String.replace("\t", tab) |> Validate.printable())
  end

  # The description's own: the caret is put back where the paste left it,
  # less whatever went before it (`FieldText.put/3` moves it to the end), so
  # a typed tab's caret steps back over it (QA B-442, B-443).
  defp untabbed_description(scene, text) do
    clean_fun = cleaner(scene, :description_editor, text)
    FieldText.put_cleaned(scene, :description_editor, text, clean_fun)
  end

  defp field_text(%{assigns: %{state: %{draft: %{title: title}}}}, :title_editor), do: title

  defp field_text(%{assigns: %{state: %{draft: %{description: text}}}}, :description_editor),
    do: text

  defp field_text(%{assigns: %{state: %{tag_text: text}}}, :tag_editor), do: text
  defp field_text(%{assigns: %{state: %{subtask_text: text}}}, :subtask_field), do: text
  defp field_text(_scene, _id), do: nil

  defp save(scene, route \\ :key) do
    state = scene.assigns.state

    case {current_todo(state), state.draft} do
      {%Memelex.TidBit{uuid: uuid}, %{} = draft} ->
        # The store's copy misses a write from another program (standalone
        # TodoMe beside Merlinex, a script): no event reaches it, and Save
        # wrote over that text unseen. The stored tidbit, read now, has it
        # (Merlinex M-333, F-255).
        case TodoStore.stored(uuid) do
          # Another program deleted it (a soft delete, no event): the list
          # still shows it and the editor is up, but Save wrote the draft
          # into the deleted row unseen (Merlinex M-338, F-258). Treat it as
          # gone, as below.
          {:ok, %Memelex.TidBit{deleted?: true}} ->
            deleted_elsewhere(scene, draft)

          {:ok, todo} ->
            case new_clashes(draft, todo, state) do
              clashes when clashes == %{} -> write(scene, todo, draft, route)
              clashes -> warn_overwrite(scene, clashes)
            end

          {:error, message} ->
            ViewStore.show_status(message, :warning)
            scene
        end

      # Another client deleted the TODO under the editor, which keeps the
      # draft drawn: Save did nothing and said nothing. Say so, and leave the
      # editor up so the draft can still be copied out (QA B-400).
      {nil, %{} = draft} when is_binary(state.view.selected_uuid) ->
        deleted_elsewhere(scene, draft)

      _nothing_open ->
        scene
    end
  end

  defp deleted_elsewhere(scene, draft) do
    title = (scene.assigns.state.field_seed || draft).title
    ViewStore.show_status("\"#{title || "Untitled"}\" was deleted elsewhere", :warning)
    scene
  end

  # A field the user changed since the edit began that another client (the
  # Story River, an agent) also changed meanwhile, to something else: Save
  # would write over that newer text unseen (Merlinex M-331, F-253, Q-011).
  # `%{field => stored text}`, without those a Save already warned about
  # while the stored text is still the same.
  defp new_clashes(draft, todo, state) do
    stored = %{title: todo.title || "", description: todo.data || ""}

    for key <- [:title, :description],
        Map.fetch!(draft, key) != Map.fetch!(state.edit_base, key),
        Map.fetch!(stored, key) != Map.fetch!(state.edit_base, key),
        Map.fetch!(draft, key) != Map.fetch!(stored, key),
        Map.get(state.overwrite_warned, key) != Map.fetch!(stored, key),
        into: %{},
        do: {key, Map.fetch!(stored, key)}
  end

  # Nothing is written and the editor stays up with the draft, so the user
  # can merge by hand; Save again overwrites (the river's "Changed outside
  # Merlinex! Overwrite the stored version?" asks the same, M-84).
  defp warn_overwrite(scene, clashes) do
    state = scene.assigns.state

    fields =
      case Map.keys(clashes) |> Enum.sort(:desc) do
        [:title, :description] -> "Title and description were"
        [:title] -> "Title was"
        [:description] -> "Description was"
      end

    ViewStore.show_status(
      "#{fields} changed elsewhere since you began editing. Save again to overwrite.",
      :warning
    )

    assign(scene, state: %{state | overwrite_warned: Map.merge(state.overwrite_warned, clashes)})
  end

  defp write(scene, todo, draft, route) do
    state = scene.assigns.state
    ref = make_ref()

    TodoStore.update_todo(
      todo.uuid,
      edits(draft, state.field_seed || draft, todo, state),
      ref
    )

    # The store refuses a blank title and the status bar says why. Keep
    # the editor open, so the draft (description and all) isn't thrown
    # away with it (QA B-031). Any other Save closes it once it has
    # landed: a busy memex refuses it too (QA B-436).
    if not Validate.blank?(draft.title) do
      assign(scene, state: %{state | pending_save: {ref, route, draft}})
    else
      refused(scene, route)
    end
  end

  # The store's answer to this pane's pending Save. A landed one closes the
  # editor, unless the draft has moved on since; a refused one keeps it
  # open with the draft, and the status bar says why (QA B-436).
  defp saved(scene, %{pending_save: {ref, route, draft}} = state) do
    case state.todos do
      %{last_write: {^ref, :ok}} ->
        if state.draft == draft, do: ViewStore.set_editing(false)
        # What is stored now is this Save's text: a draft typed on since
        # clashes only with a later write from elsewhere (M-331).
        base = Map.take(draft, [:title, :description])

        {scene,
         %{
           state
           | pending_save: nil,
             edit_base: Map.merge(state.edit_base, base),
             overwrite_warned: %{}
         }}

      %{last_write: {^ref, :error}} ->
        scene = refused(assign(scene, state: %{state | pending_save: nil}), route)
        {scene, scene.assigns.state}

      _not_yet ->
        {scene, state}
    end
  end

  defp saved(scene, state), do: {scene, state}

  # Only what the user changed since the editor opened (`base`): a field
  # another client wrote meanwhile keeps that write, and labels merge with
  # it (QA B-127). A blank title is always sent, so the store refuses it.
  defp edits(draft, base, todo, state) do
    tags = TagEditor.with_pending(draft.tags, TagEditor.pending(state, draft.tags))

    %{}
    |> then(fn attrs ->
      if draft.title != base.title or Validate.blank?(draft.title),
        do: Map.put(attrs, :title, draft.title),
        else: attrs
    end)
    |> then(fn attrs ->
      if draft.description != base.description,
        do: Map.put(attrs, :description, draft.description),
        else: attrs
    end)
    |> then(fn attrs ->
      if tags != base.tags,
        do: Map.put(attrs, :tags, Tags.merge_edit(Tags.editor_tags(todo.tags), base.tags, tags)),
        else: attrs
    end)
  end

  # Only the title can be refused, so it takes the keyboard. Ctrl+S kept it
  # in its field; a Save press blurred whichever field had it, and that
  # field's `focus_lost` arrives after this, so the title waits for it, or
  # for a moment if no field had the keyboard (QA B-116).
  defp refused(scene, :key), do: scene

  defp refused(scene, :click) do
    Process.send_after(self(), :refocus_title, 150)
    assign(scene, state: %{scene.assigns.state | refocus_title: true})
  end

  # The tag field opens its band as a click into it does (QA B-146).
  defp focus_editor(%{assigns: %{state: %{editor_field: :tag_editor} = state}} = scene) do
    Scenic.Scene.put_child(scene, :title_editor, :blur)
    Scenic.Scene.put_child(scene, :description_editor, :blur)
    Scenic.Scene.put_child(scene, :tag_editor, :focus)

    rerender(scene, %{
      state
      | refocus_title: false,
        blurred_field: nil,
        tag_query: state.tag_text,
        tag_scroll: 0,
        tag_highlight: nil
    })
  end

  defp focus_editor(%{assigns: %{state: %{editor_field: :description_editor} = state}} = scene) do
    Scenic.Scene.put_child(scene, :title_editor, :blur)
    Scenic.Scene.put_child(scene, :tag_editor, :blur)
    Scenic.Scene.put_child(scene, :description_editor, :focus)
    assign(scene, state: %{state | refocus_title: false, blurred_field: nil})
  end

  defp focus_editor(scene), do: focus_title(scene)

  # A field pressed after the search bar had the keys takes them without
  # the view hearing, which then says `:list`; the hand-back after a refused
  # press needs `:details` to find the field again (QA B-276).
  defp claim_details_focus(%{editing?: true, focus: focus}) when focus != :details,
    do: ViewStore.set_focus(:details)

  defp claim_details_focus(_view), do: :ok

  # One focused field: a click that reached the description under a dialog
  # may have focused it as well (QA B-098).
  defp focus_title(scene) do
    Scenic.Scene.put_child(scene, :description_editor, :blur)
    Scenic.Scene.put_child(scene, :tag_editor, :blur)
    Scenic.Scene.put_child(scene, :title_editor, :focus)

    state = %{
      scene.assigns.state
      | editor_field: :title_editor,
        refocus_title: false,
        blurred_field: nil
    }

    assign(scene, state: state)
  end

  defp press({:subtask_check, uuid}, scene), do: complete_once(scene, uuid)

  # Every press here that opens a TODO (a link, "Linked from", "↳ parent")
  # comes through this clause. A refused open leaves the highlight where it
  # was, as a refused row click does (QA B-219).
  defp press({:subtask_open, uuid}, scene) do
    unless ViewStore.switch_refused?(uuid), do: TodoStore.set_cursor(uuid)
    ViewStore.open_details(uuid)
    {:noreply, scene}
  end

  # A description link (QA B-075 piece 2) opens a TODO as a subtask row
  # does, even one the filter hides. Any other tidbit only says so:
  # standalone TodoMe shows TODOs alone (PR-STRUCT-02).
  defp press({:description_link, uuid}, scene) do
    case Enum.find(scene.assigns.state.todos.all, &(&1.uuid == uuid)) do
      %Memelex.TidBit{} ->
        press({:subtask_open, uuid}, scene)

      nil ->
        ViewStore.show_status("That link is to a memex note, not a TODO: TodoMe opens TODOs only")
        {:noreply, scene}
    end
  end

  # A name on the "Linked from" line opens that TODO, as a subtask row does
  # (QA B-075 piece 4).
  defp press({:linked_from, uuid}, scene), do: press({:subtask_open, uuid}, scene)

  # A name on "Blocked by" or "Blocks" opens that TODO the same way (QA
  # B-275 piece 3a).
  defp press({:blocker_open, uuid}, scene), do: press({:subtask_open, uuid}, scene)
  defp press({:blocks_open, uuid}, scene), do: press({:subtask_open, uuid}, scene)

  # A blocker's × removes only that link: both TODOs stay, and the waiting
  # TODO's history names the blocker (U-011).
  defp press({:blocker_remove, uuid}, scene) do
    state = scene.assigns.state

    with %Memelex.TidBit{} = todo <- current_todo(state),
         {^uuid, blocker} <- List.keyfind(Blockers.blockers(state.todos.all, todo), uuid, 0) do
      TodoStore.remove_blocker(todo.uuid, uuid)
      ViewStore.show_status("No longer blocked by #{blocker_name(blocker)}")
    end

    {:noreply, scene}
  end

  defp press(:open_parent, scene) do
    state = scene.assigns.state

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %Memelex.TidBit{uuid: uuid} <- parent_of(state, todo) do
      press({:subtask_open, uuid}, scene)
    else
      _no_parent -> {:noreply, scene}
    end
  end

  # Only the link goes: both TODOs stay, and the child's history names the
  # old parent, so it can be put back (QA B-076 piece 4, U-008 item 9).
  defp press(:detach_parent, scene) do
    state = scene.assigns.state

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %Memelex.TidBit{} = parent <- parent_of(state, todo) do
      TodoStore.set_parent(todo.uuid, nil)
      ViewStore.show_status("No longer a subtask of \"#{parent.title || "Untitled"}\"")
    end

    {:noreply, scene}
  end

  # A press on a link row picks it; the press blurred the description, so
  # the keyboard goes back to it (QA B-075 piece 3).
  defp press(id, scene) when id in @link_pick_ids do
    state = scene.assigns.state
    index = Enum.find_index(@link_pick_ids, &(&1 == id))

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %{} = found <- live_link_query(state),
         %{} = choice <- Enum.at(link_choices(state, todo, found) || [], index) do
      Process.send_after(self(), :keep_typing, @keep_typing_ms)
      {:noreply, scene |> undo_step_before_pick(found, choice) |> pick_link(found, choice)}
    else
      _gone -> {:noreply, scene}
    end
  end

  # A press on the link box that misses every row picks nothing, and the
  # description it blurred gets the keyboard back (QA B-209).
  defp press(:link_pick_box, scene) do
    Process.send_after(self(), :keep_typing, @keep_typing_ms)
    {:noreply, scene}
  end

  defp press(id, scene) when id in @parent_pick_ids do
    state = scene.assigns.state
    index = Enum.find_index(@parent_pick_ids, &(&1 == id))

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %{uuid: uuid} <- Enum.at(parent_choices(state, todo) || [], index) do
      {:noreply, pick_parent(scene, uuid)}
    else
      _gone -> {:noreply, scene}
    end
  end

  defp press(id, scene) when id in @blocker_pick_ids do
    state = scene.assigns.state
    index = Enum.find_index(@blocker_pick_ids, &(&1 == id))

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %{uuid: uuid} <- Enum.at(blocker_choices(state, todo) || [], index) do
      {:noreply, pick_blocker(scene, uuid)}
    else
      _gone -> {:noreply, scene}
    end
  end

  defp press(:blocker_pick_box, scene) do
    Process.send_after(self(), :keep_picking_blocker, @keep_typing_ms)
    {:noreply, box_pressed(scene)}
  end

  # A press on the candidate box that misses every row picks nothing, and
  # the field it blurred gets the keyboard back (QA B-194).
  defp press(:parent_pick_box, scene) do
    Process.send_after(self(), :keep_picking_parent, @keep_typing_ms)
    {:noreply, scene}
  end

  # The whole New TODO dialog for a child, its parent chosen already
  # (QA Q-025 piece a); the field beside it stays the quick way. A title
  # half-typed there moves into the dialog: left behind, it was lost to the
  # dialog and kept the pane "editing in progress" afterwards (QA B-329).
  defp press(:new_subtask, scene) do
    state = scene.assigns.state

    case current_todo(state) do
      %Memelex.TidBit{} = todo ->
        if Validate.blank?(state.subtask_text) do
          ViewStore.open_new_todo(%{parent_uuid: todo.uuid})
          {:noreply, scene}
        else
          ViewStore.open_new_todo(%{
            parent_uuid: todo.uuid,
            title: String.trim(state.subtask_text)
          })

          # The dialog has the title now; Ctrl+Z here must not bring a copy.
          take_field(scene, :subtask_field)
          {:noreply, scene |> assign(state: %{state | subtask_text: ""}) |> report_unsaved()}
        end

      nil ->
        {:noreply, scene}
    end
  end

  defp press(:subtask_more, scene), do: {:noreply, page_subtasks(scene, @subtask_rows)}
  defp press(:subtask_less, scene), do: {:noreply, page_subtasks(scene, -@subtask_rows)}

  defp press(:history_earlier, scene),
    do: {:noreply, page_history(scene, history_shown(scene.assigns.state.frame))}

  defp press(:history_newer, scene),
    do: {:noreply, page_history(scene, -history_shown(scene.assigns.state.frame))}

  defp press(:edit_todo, scene) do
    ViewStore.set_editing(true)
    {:noreply, scene}
  end

  # A double-click's second press reopened what its first had completed, so
  # the button seemed dead (QA B-223, B-154's family).
  defp press(:complete_todo, scene) do
    case current_todo(scene.assigns.state) do
      %Memelex.TidBit{uuid: uuid} -> complete_once(scene, uuid)
      nil -> {:noreply, scene}
    end
  end

  defp press(:delete_todo, scene) do
    ViewStore.open_dialog(:confirm_delete)
    {:noreply, scene}
  end

  # The picked TODO's link replaces the `[[query`, and the caret goes just
  # after it.
  defp pick_link(scene, %{text: text} = found, %{uuid: uuid, title: title}) do
    {text, caret} = Links.complete(text, found, title, uuid)
    Scenic.Scene.put_child(scene, :description_editor, text)
    Scenic.Scene.put_child(scene, :description_editor, {:action, {:set_cursor, caret}})
    scene = put_draft(scene, :description, text)
    rerender(scene, %{scene.assigns.state | link_query: nil})
  end

  # Contrib's text put keeps no undo step, so before a pick by mouse the link
  # is inserted after the query, which pushes the text and caret as typed;
  # the pick's put then drops the query. Ctrl+Z went to the query less its
  # last letter (QA B-453). An Enter pick needs none: its newline was one.
  defp undo_step_before_pick(scene, %{to: to}, %{uuid: uuid, title: title}) do
    link = Links.link(title, uuid)
    Scenic.Scene.put_child(scene, :description_editor, {:action, {:set_cursor, to}})
    Scenic.Scene.put_child(scene, :description_editor, {:action, {:insert_text, link}})
    scene
  end

  # `text` is the open query's text with a newline typed at the caret, and
  # the picker offers something: Enter, meant as a pick.
  defp enter_on_link(state, text) do
    with %{text: old, to: {line, col}} = found <- live_link_query(state),
         true <- text == newline_at(old, line, col),
         %Memelex.TidBit{} = todo <- current_todo(state),
         [_ | _] = rows <- link_rows(state, todo, found) do
      {found, Enum.at(rows, min(state.link_highlight, length(rows) - 1))}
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

  # The open TODO goes under the picked one: `set_parent/2` records the old
  # parent in its history, refuses a loop and opens the new parent's row, so
  # the list still shows this one (QA Q-025 piece c).
  defp pick_parent(scene, uuid) do
    state = scene.assigns.state

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %Memelex.TidBit{} = parent <- Enum.find(state.todos.all, &(&1.uuid == uuid)) do
      TodoStore.set_parent(todo.uuid, uuid)

      ViewStore.show_status(
        "Moved \"#{todo.title || "Untitled"}\" under \"#{parent.title || "Untitled"}\""
      )

      take_field(scene, :parent_pick_field)

      if parent_pick_place(state.frame) == nil or lower_layout(state.frame.size.height) == :hidden,
        do: give_back(scene, :parent_pick_field, :parent_pick)

      rerender(scene, %{state | parent_query: ""})
    else
      _gone -> scene
    end
  end

  # The open TODO waits on the picked one. A pick that would close a loop
  # stays listed (U-011: the picker refuses it and says why), so the store's
  # refusal, `last_error`, is the status line; a success says so itself.
  defp pick_blocker(scene, uuid) do
    state = scene.assigns.state

    with %Memelex.TidBit{} = todo <- current_todo(state),
         %Memelex.TidBit{} = blocker <- Enum.find(state.todos.all, &(&1.uuid == uuid)) do
      TodoStore.add_blocker(todo.uuid, uuid)

      unless Blockers.would_loop?(state.todos.all, todo.uuid, uuid),
        do: ViewStore.show_status("Now blocked by \"#{blocker.title || "Untitled"}\"")

      take_field(scene, :blocker_pick_field)

      if blocker_place(state) == nil,
        do: give_back(scene, :blocker_pick_field, :blocker_pick)

      rerender(scene, %{state | blocker_query: ""})
    else
      _gone -> scene
    end
  end

  # Whether a view-mode field is on screen, by the rules `pickers/4` parks
  # them by.
  defp drawn?(state, :subtask_field), do: lower_layout(state.frame.size.height) != :hidden

  defp drawn?(state, :parent_pick_field),
    do: drawn?(state, :subtask_field) and parent_pick_place(state.frame) != nil

  defp drawn?(state, :blocker_pick_field), do: blocker_place(state) != nil

  # A field a shrink parked kept the keyboard after its Enter, and the next
  # `j` went into a field nobody could see (QA B-351): the list takes it.
  defp give_back(scene, field, focus) do
    Scenic.Scene.put_child(scene, field, :blur)
    ViewStore.release_focus(focus)
  end

  # The calendar a date picker drops, in pane-local coordinates: contrib
  # draws it 240×286, 2 px under the picker, and `pickers/6` places those.
  defp hold_calendar(scene, picker) do
    pad = Theme.space(:lg)
    left = if picker == :planned_date, do: pad + 190, else: pad
    top = @dates_y + Theme.height(:control) + 2
    Dropdown.hold_after_open(scene, {left, top, left + 240, top + 286})
  end

  defp with_todo(scene, fun) do
    case current_todo(scene.assigns.state) do
      %Memelex.TidBit{} = todo -> fun.(todo)
      nil -> :ok
    end

    {:halt, scene}
  end

  defp put_draft(scene, key, value) do
    draft =
      Map.put(scene.assigns.state.draft || %{title: "", description: "", tags: []}, key, value)

    report_unsaved(assign(scene, state: %{scene.assigns.state | draft: draft}))
  end

  # The text a theme switch carried over (T-177 part 2), put back into the
  # fields it was typed in. The editor's title and description are put only
  # where they differ from the stored TODO the new fields were seeded with.
  # The draft is rebased on that stored TODO first: a field the user had not
  # touched takes what is stored now, so Save keeps a write made elsewhere
  # while the pane was gone, as it does for one made while the editor is up
  # (QA B-127). Merlinex stops this pane on a view switch, and the same TODO
  # can be saved from its Story River meanwhile (Merlinex M-146, F-099).
  defp put_carry(scene, carry) do
    for {id, text} <- [
          subtask_field: carry.subtask_text,
          parent_pick_field: carry.parent_query,
          blocker_pick_field: carry.blocker_query
        ],
        text != "",
        do: Scenic.Scene.put_child(scene, id, text)

    state = scene.assigns.state

    if carry.editing? and state.view.editing? and is_map(carry.draft) and is_map(state.draft) do
      carry = %{carry | draft: rebased_draft(carry, state.draft)}

      for {id, key} <- [title_editor: :title, description_editor: :description],
          Map.get(carry.draft, key) != Map.get(state.draft, key),
          do: Scenic.Scene.put_child(scene, id, Map.get(carry.draft, key))

      if carry.tag_text != "", do: Scenic.Scene.put_child(scene, :tag_editor, carry.tag_text)

      scene
      |> rerender(%{state | draft: carry.draft, edit_base: carry.base})
      |> report_unsaved()
      |> keep_keyboard(carry)
      |> keep_description_caret(carry)
    else
      keep_keyboard(scene, carry)
    end
  end

  # The carried draft's own edits (what differs from the base its editor
  # opened on) laid over `stored`, the draft of the TODO as stored now.
  # Labels merge as Save merges them.
  defp rebased_draft(%{draft: draft, base: %{} = base}, stored) do
    pick = fn key ->
      if Map.fetch!(draft, key) != Map.fetch!(base, key),
        do: Map.fetch!(draft, key),
        else: Map.fetch!(stored, key)
    end

    tags =
      if draft.tags != base.tags,
        do: Tags.merge_edit(stored.tags, base.tags, draft.tags),
        else: stored.tags

    %{draft | title: pick.(:title), description: pick.(:description), tags: tags}
  end

  # The description box comes back with its caret where it was, which
  # scrolls the box to it (T-177 part 4b, shell spec §7 item 11): the box
  # was rebuilt at its first line, the caret after the last typed line out
  # of view. Contrib's text field takes no starting scroll, so this is the
  # floor the designer allowed: the caret in view. A box scrolled by typing
  # comes back exactly; one wheeled away from its caret comes back at the
  # caret (DEVIATIONS.md). Last, after the text put that moved the caret to
  # the end and the render that follows it.
  defp keep_description_caret(scene, %{description_caret: {_line, _col} = caret}) do
    Scenic.Scene.put_child(scene, :description_editor, {:action, {:set_cursor, caret}})
    scene
  end

  defp keep_description_caret(scene, _carry), do: scene

  # The pane field that had the keyboard when ⋯ was pressed (T-181).
  defp menu_field(scene) do
    focus = Map.get(scene.assigns.state.view, :focus)
    now = System.monotonic_time(:millisecond)

    case scene.assigns[:field_lost] do
      _ when focus in @pane_fields -> focus
      {field, at} when focus == :list and now - at <= @menu_blur_ms -> field
      _other -> nil
    end
  end

  defp dialog_return_field(_scene, focus) when focus in @pane_fields, do: focus

  defp dialog_return_field(scene, :list) do
    at = scene.assigns[:menu_closed_at]

    if is_integer(at) and System.monotonic_time(:millisecond) - at <= @menu_blur_ms,
      do: scene.assigns[:menu_field]
  end

  defp dialog_return_field(_scene, _focus), do: nil

  defp field_lost(scene, focus),
    do: assign(scene, field_lost: {focus, System.monotonic_time(:millisecond)})

  # A switch from the menu reads `:list` once the ⋯ press has blurred a
  # field here: the carry names that field instead (T-181).
  defp carried_focus(scene) do
    case Map.get(scene.assigns.state.view, :focus) do
      :list -> scene.assigns[:menu_field] || :list
      focus -> focus
    end
  end

  # The field that had the keyboard when ⋯ was pressed has it again (T-179,
  # QA F-051): the keyboard's place is part of "colour only" (shell spec
  # §4). Without it the editor read Editing with no field focused: typing
  # and Ctrl+S went nowhere, and Esc, the pane's own key, threw the carried
  # edit away. The caret comes back at the end of the text the put left.
  # The press on ⋯ blurred a subtask or picker field, which released the
  # focus to `:list`; the field it came from goes first, then the first
  # with text, as after a dialog (`:open_held`). Later, by a message: a
  # render still queued would build that field again, unfocused.
  defp keep_keyboard(%{assigns: %{state: state}} = scene, carry) do
    focus = Map.get(carry, :focus)

    cond do
      focus == :details and carry.editing? and state.view.editing? ->
        editor_field = Map.get(carry, :editor_field) || :title_editor
        focus_editor(assign(scene, state: %{state | editor_field: editor_field}))

      focus in [:list | @pane_fields] and not state.view.editing? ->
        Process.send_after(self(), {:keep_carried_focus, focus}, @keep_typing_ms)
        scene

      true ->
        scene
    end
  end

  # Tells the store when the pane starts or stops holding unsaved text, so
  # opening another TODO is refused instead of throwing it away (QA B-123).
  # Compared with the snapshot rather than remembered here: opening another
  # TODO or closing the pane resets the store's flag.
  # The unsaved Edit is kept outside the pane too, so it outlives the app
  # (Merlinex M-662). It is dropped only when the pane stops holding
  # unsaved text (a Save, a Cancel), not whenever it holds none: an Edit
  # opened again after a restart holds none until its kept draft is put
  # back, and must not throw that draft away first.
  defp report_unsaved(%{assigns: %{state: %{view: view} = state}} = scene) do
    unsaved? = unsaved?(state)
    was_unsaved? = Map.get(view, :pane_unsaved?, false)

    if is_binary(view[:selected_uuid]) and unsaved? != was_unsaved?,
      do: ViewStore.set_pane_unsaved(view.selected_uuid, unsaved?)

    cond do
      not is_binary(view[:selected_uuid]) -> :ok
      unsaved? and view.editing? -> EditDraftStore.put(view.selected_uuid, carry(scene))
      was_unsaved? and not unsaved? -> EditDraftStore.drop(view.selected_uuid)
      true -> :ok
    end

    scene
  end

  # Whether the viewer's TODO has an Edit kept outside the pane, put back by
  # the next Edit (M-662). Asked only when a TODO opens in the viewer.
  defp kept_draft?(%{editing?: false, selected_uuid: uuid}) when is_binary(uuid),
    do: match?(%{editing?: true}, EditDraftStore.get(uuid))

  defp kept_draft?(_view), do: false

  # The open TODO went (another client deleted it) under a half-typed
  # subtask or a picker query. Their fields are parked with the rest of the
  # pane, and kept, they held the keyboard and `pane_unsaved?` for text
  # nobody could see: `n` and `j` typed into it, and every row press was
  # refused as "editing in progress" (QA B-401). The subtask can't be filed,
  # so the status line names it.
  defp let_go_of_vanished(scene, old, state) do
    case {current_todo(old), current_todo(state)} do
      {%Memelex.TidBit{} = gone, nil} ->
        unless Validate.blank?(old.subtask_text) do
          ViewStore.show_status(
            ~s("#{gone.title || "Untitled"}" was deleted elsewhere: ) <>
              ~s(subtask "#{String.trim(old.subtask_text)}" not added),
            :warning
          )
        end

        for field <- [:subtask_field, :parent_pick_field, :blocker_pick_field] do
          take_field(scene, field)
          Scenic.Scene.put_child(scene, field, :blur)
        end

        for focus <- [:subtask, :parent_pick, :blocker_pick], do: ViewStore.release_focus(focus)
        # An open Status or Priority list is not drawn on the missing page,
        # but its capture ate the next press anywhere in the window.
        if state.open_dropdown != nil, do: release_input(scene)

        state = %{
          state
          | subtask_text: "",
            parent_query: "",
            blocker_query: "",
            open_dropdown: nil,
            hover: nil
        }

        scene = scene |> assign(state: state) |> report_unsaved()
        {scene, state}

      _still_here_or_none_open ->
        {scene, state}
    end
  end

  defp wants_keys?(view),
    do: view.editing? or Map.get(view, :focus) in [:subtask, :parent_pick, :blocker_pick]

  defp unsaved?(state) do
    not Validate.blank?(state.subtask_text) or
      (state.view.editing? and edited?(state))
  end

  defp edited?(%{draft: %{} = draft} = state) do
    case current_todo(state) do
      %Memelex.TidBit{} = todo -> edits(draft, state.field_seed || draft, todo, state) != %{}
      nil -> false
    end
  end

  defp edited?(_no_draft), do: false

  defp sync_draft(state) do
    case current_todo(state) do
      nil ->
        %{
          state
          | draft: nil,
            field_seed: nil,
            edit_base: nil,
            overwrite_warned: %{},
            editor_born: nil,
            editor_sent: nil
        }

      todo ->
        draft = %{
          title: todo.title || "",
          description: todo.data || "",
          tags: Tags.editor_tags(todo.tags)
        }

        sizes = editor_sizes(state.frame)
        %{
          state
          | draft: draft,
            field_seed: draft,
            edit_base: draft,
            overwrite_warned: %{},
            editor_born: sizes,
            editor_sent: sizes
        }
    end
  end

  # The editor's title and description follow the pane's size in place.
  # A new size in their params re-inited them from `field_seed`, dropping
  # the typing and the keyboard (QA B-203); rebuilt from their live text
  # instead, each re-init still started another caret-blink timer that
  # nothing stopped (QA B-340). So their params keep the size they were
  # born with, and the size goes by `{:update_settings, _}`.
  defp size_editor_fields(%{assigns: %{state: %{view: %{editing?: true}}}} = scene) do
    %{frame: frame, editor_sent: sent} = state = scene.assigns.state
    sizes = editor_sizes(frame)

    for {id, size} <- sizes, sent != nil and Map.fetch!(sent, id) != size do
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: size})
      Scenic.Scene.put_child(scene, id, {:update_settings, %{frame: frame}})
    end

    assign(scene, state: %{state | editor_sent: sizes})
  end

  defp size_editor_fields(scene), do: scene

  # The title's and description's sizes for a pane frame (the tag field's is
  # fixed). Never under a minimum, so a pane still opening is no zero frame.
  defp editor_sizes(%{size: %{width: width, height: height}}) do
    width = max(width - Theme.space(:lg) * 2, 120)

    %{
      title_editor: {width, Theme.height(:control)},
      description_editor: {width, max(height - 240 - @editor_tags_h, 80)}
    }
  end

  # "make subtask of…" and "+ blocked by…" are built with one fixed param
  # and sized here, in place. Contrib's TextField has no `handle_update/3`,
  # so a changed param re-runs its `init/3`, which starts another caret-blink
  # timer without stopping the last: every pane open and resize added one,
  # the caret all but vanished and the timers never stopped (QA B-340). The
  # in-place path also keeps the query and caret through a resize (B-206).
  defp size_pickers(scene) do
    %{frame: frame} = scene.assigns.state
    sent = Map.get(scene.assigns, :picker_widths, picker_widths(nil))
    widths = picker_widths(frame)

    for {id, width} <- widths, Map.fetch!(sent, id) != width do
      size = {width, Theme.height(:control)}
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: size})
      Scenic.Scene.put_child(scene, id, {:update_settings, %{frame: frame}})
    end

    assign(scene, picker_widths: widths)
  end

  # Each picker's width from the frame alone: parked, a field's width shows
  # nowhere, so it needn't follow the parking. `nil` is the width both are
  # built with.
  defp picker_widths(%{size: %{width: width}} = frame) when width > 0 do
    parent_w =
      case parent_pick_place(frame) do
        {_place, _x, w} -> w
        nil -> @parent_pick_max_w
      end

    blocker_w =
      case blocker_pick_place(frame, 0) do
        {_x, _y, w} -> w
        nil -> @parent_pick_max_w
      end

    %{parent_pick_field: parent_w, blocker_pick_field: blocker_w}
  end

  defp picker_widths(_frame),
    do: %{parent_pick_field: @parent_pick_max_w, blocker_pick_field: @parent_pick_max_w}

  defp add_tag(scene, tag) do
    state = scene.assigns.state

    case TagEditor.add(state.draft.tags, tag) do
      {:added, tags} ->
        state = %{
          state
          | draft: %{state.draft | tags: tags},
            tag_text: "",
            tag_query: "",
            tag_scroll: 0,
            tag_highlight: nil
        }

        scene = scene |> rerender(state) |> report_unsaved()
        take_field(scene, :tag_editor)
        scene

      :unchanged ->
        scene
    end
  end

  # Complete and the subtask rows' checks: a press on the same TODO within
  # `@double_click_ms` of the last is the same click (QA B-223).
  defp complete_once(scene, uuid) do
    now = System.monotonic_time(:millisecond)

    case scene.assigns[:last_complete] do
      {^uuid, at} when now - at < @double_click_ms -> :repeat
      _first -> complete(scene, uuid)
    end

    {:noreply, assign(scene, last_complete: {uuid, now})}
  end

  # Asks first when the TODO still has open subtasks (QA B-076 piece 3b).
  defp complete(scene, uuid),
    do: Commands.run(Commands.complete(scene.assigns.state.todos.all, uuid))

  defp current_todo(%{todos: todos, view: %{selected_uuid: uuid}}) when is_binary(uuid) do
    Enum.find(todos.all, &(&1.uuid == uuid))
  end

  defp current_todo(_state), do: nil

  # ── rendering ─────────────────────────────────────────────────────────────

  # The pane's background and its two date pickers, which every branch that
  # shows a TODO starts from.
  #
  # An attempt on 2026-08-30 to have *every* branch start here — so the
  # pickers held one graph position whether or not a TODO was open, and were
  # never destroyed — took the suite from 12/14 to 1/14 with hundreds of
  # DatePicker init crashes. The reasoning still looks right and the cause was
  # not found; it is written up in USER_STORIES.md. Do not retry it without
  # first working out what actually happened.
  # The background every branch starts from. The pickers used to be drawn
  # here too, right after it — a leftover from when graph *position* was
  # believed to key a child. It never did (names do), and drawing them first
  # put them at the bottom of the z-order, so an open date-picker calendar
  # rendered BEHIND the description box (hand-QA, 2026-08-30). They now go in
  # through `pickers/3`, which every branch calls LAST: same names, so the
  # components survive every branch change; last position, so the calendar
  # opens over everything.
  defp prefix(frame, _todo, _show_pickers?) do
    Scenic.Primitives.rect(Graph.build(), frame.size.box, fill: Theme.color(:surface))
  end

  # Both pickers, in every branch, always — a branch that omitted them would
  # stop their processes (Scenic diffs children by name) and reintroduce the
  # init-race crash. Hidden means parked off-screen, never absent.
  defp pickers(graph, todo, show_pickers?, frame),
    do: pickers(graph, todo, show_pickers?, frame, blocker_pick_place(frame, 0))

  defp pickers(graph, todo, show_pickers?, frame, blocker_place) do
    pad = Theme.space(:lg)
    control_h = Theme.height(:control)
    {dx, dy} = if show_pickers?, do: {0, 0}, else: {@parked, @parked}

    # The subtask field goes where its section does, and is parked with it
    # when the window is too short for the section (QA B-035).
    field_at =
      case show_pickers? && lower_layout(frame.size.height) do
        {_sections, top} -> {pad, top + 134}
        _hidden -> {@parked, @parked}
      end

    # "Make subtask of…" sits right of New subtask…, or beside the first
    # subtask row when that is too narrow (QA B-191), and goes with them.
    # Their widths go in place, by `size_pickers/1`: a param that changed
    # would re-init them (QA B-340).
    parent_at =
      case {field_at, parent_pick_place(frame)} do
        {{^pad, y}, {:beside_button, px, _width}} -> {pad + px, y}
        {{^pad, y}, {:beside_rows, px, _width}} -> {pad + px, y - 124}
        _parked -> {@parked, @parked}
      end

    # "+ blocked by…" goes in the foot, right of Delete, in every window
    # tall enough for the pane (QA B-275 piece 3b), or on its own row above
    # the foot when Delete leaves no room (QA B-317). The pane's width is
    # half the window's, often a float, so the room is too (QA B-282).
    blocker_at =
      case show_pickers? && blocker_place do
        {x, y, _width} -> {pad + x, y}
        _parked -> {@parked, @parked}
      end

    graph
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {240, control_h}}),
        id: :subtask_field,
        mode: :single_line,
        input_mode: :direct,
        # Focused only by a press the hit test gives it, never one on a
        # dialog or scrim drawn over it (T-122, T-123, T-85, T-110).
        hit_test_press: true,
        initial_text: "",
        # Says what the blank field is for (QA Q-015's last half).
        placeholder: "+ add a subtask…",
        font: Theme.font(Theme.font_size(:small)),
        colors: Theme.field_colors(:sunken)
      },
      id: :subtask_field,
      translate: field_at
    )
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {@parent_pick_max_w, control_h}}),
        id: :parent_pick_field,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        initial_text: "",
        placeholder: "\u21b3 make subtask of\u2026",
        font: Theme.font(Theme.font_size(:small)),
        colors: Theme.field_colors(:sunken)
      },
      id: :parent_pick_field,
      translate: parent_at
    )
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {@parent_pick_max_w, control_h}}),
        id: :blocker_pick_field,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        initial_text: "",
        # No ⛓: the field font has no such glyph, and drew a box.
        placeholder: "+ blocked by\u2026",
        font: Theme.font(Theme.font_size(:small)),
        colors: Theme.field_colors(:sunken)
      },
      id: :blocker_pick_field,
      translate: blocker_at
    )
    # The pickers go last, so an open calendar is drawn over the three
    # fields above, which its last row reaches in a short window (QA B-337).
    |> NamedComponent.add(DatePicker, picker_data(:due_date, todo),
      id: :due_date,
      translate: {pad + dx, @dates_y + dy}
    )
    |> NamedComponent.add(DatePicker, picker_data(:planned_date, todo),
      id: :planned_date,
      translate: {pad + 190 + dx, @dates_y + dy}
    )
  end

  defp picker_data(id, todo) do
    {which, placeholder} = if id == :due_date, do: {:due, "Due date"}, else: {:planned, "Planned"}

    %{
      frame: Widgex.Frame.new(%{pin: {0, 0}, size: {170, Theme.height(:control)}}),
      id: id,
      selected: picker_date(todo, which),
      placeholder: placeholder,
      # The calendar marks the Settings zone's today, not UTC's (QA B-096).
      today: &TodoMe.Core.Clock.today/0,
      colors: Theme.date_picker_colors(),
      # The mono family at the size of the dropdowns beside it (F-349).
      font: Theme.font_name(),
      font_size: Theme.font_size(:body)
    }
  end

  # A picker shows a picked day at once, and its graph data is the stored
  # date, which a refused write leaves as it was: Scenic then sends the
  # picker nothing, and its button kept the day the memex refused. Each
  # fresh refusal hands both pickers what is stored (QA B-438). A TODO
  # refused because it was deleted elsewhere has left the list by then, and
  # the pickers get what the graph now holds, no date: kept, the refused day
  # showed in the Due picker of every TODO opened next, whose graph data was
  # the same `nil` (Merlinex M-355, F-274).
  defp reset_pickers_on_refusal(scene, old_todos, %{todos: todos} = state) do
    refused? =
      is_binary(todos.last_error) and
        todos.last_error_at != Map.get(old_todos || %{}, :last_error_at)

    if refused? do
      todo = current_todo(state)

      Enum.reduce([:due_date, :planned_date], scene, fn id, acc ->
        case Scenic.Scene.update_child(acc, id, picker_data(id, todo)) do
          %Scenic.Scene{} = updated -> updated
          _no_children -> acc
        end
      end)
    else
      scene
    end
  end

  # `{x from the pane's padding, y, width}` of "+ blocked by…", or nil. Under
  # about 1060 px Delete leaves less than a useful field, and the field was
  # parked: no route at all to add a link (QA B-317). It then takes its own
  # row above the foot, where History gives up its last two lines; in a
  # window too short for History that row is the subtask field's, so it
  # stays parked there, as the subtasks do. Where the subtasks are hidden
  # the row is free again, and the field takes it when its four-row box
  # opens clear of the date pickers, which hear a press under the box
  # (QA B-349). Between those two, where Subtasks is drawn without History,
  # it goes on the section's first row, left of "↳ make subtask of…", the
  # two relation fields side by side (T-121, QA F-030: 960×640 had no
  # route to add a blocker). That row is the first subtask's when there is
  # one, so then it takes the first free row under the subtasks, up to
  # three of them, and parks only when the four rows are full (T-121's
  # design answer: it vanished with one subtask over 88 px of empty pane).
  defp blocker_place(state) do
    todo = current_todo(state)
    count = if todo == nil, do: 0, else: length(children_of(state, todo))
    blocker_pick_place(state.frame, count)
  end

  defp blocker_pick_place(frame, subtask_count) do
    room = frame.size.width - Theme.space(:lg) * 2
    foot_y = frame.size.height - Theme.height(:control) - Theme.space(:md)
    row_y = foot_y - Theme.height(:control) - Theme.space(:sm)
    box_h = 24 + length(@blocker_pick_ids) * @parent_pick_row_h

    cond do
      room - @blocker_pick_x >= @parent_pick_min_w ->
        {@blocker_pick_x, foot_y, min(room - @blocker_pick_x, @parent_pick_max_w)}

      room < @parent_pick_min_w ->
        nil

      match?({:subtasks_and_history, _}, lower_layout(frame.size.height)) ->
        {0, row_y, min(room, @parent_pick_max_w)}

      match?({:subtasks, _}, lower_layout(frame.size.height)) ->
        section_row_place(frame, room, subtask_count)

      lower_layout(frame.size.height) == :hidden and
          row_y - 4 - box_h >= @dates_y + Theme.height(:control) + Theme.space(:sm) ->
        {0, row_y, min(room, @parent_pick_max_w)}

      true ->
        nil
    end
  end

  # In the Subtasks section the box opens under the field, over the empty
  # section: above it, it ran into the date pickers. It ends clear of the
  # foot, with the rows that fit. Under a second or third subtask only one
  # row would fit there, so it opens above, over the subtask rows (T-121).
  # Elsewhere it opens above (nil).
  defp blocker_box_rows(choices, frame, field_y) do
    case {lower_layout(frame.size.height), section_box_rows_under(frame, field_y)} do
      {{:subtasks, top}, rows} when field_y == top + 10 or rows >= 2 ->
        {Enum.take(choices, max(rows, 1)), field_y + Theme.height(:control) + 4}

      _above ->
        {choices, nil}
    end
  end

  defp section_box_rows_under(frame, field_y) do
    box_top = field_y + Theme.height(:control) + 4
    foot_y = frame.size.height - Theme.height(:control) - Theme.space(:md)
    div(foot_y - 4 - box_top - 24, @parent_pick_row_h)
  end

  # The four-row box fits above a field at `field_y`, clear of the date
  # pickers, which hear a press under it (QA B-349).
  defp box_fits_above?(field_y) do
    box_h = 24 + length(@blocker_pick_ids) * @parent_pick_row_h
    field_y - 4 - box_h >= @dates_y + Theme.height(:control) + Theme.space(:sm)
  end

  # Left of "↳ make subtask of…" on the Subtasks section's first row, with
  # what that field leaves, or nil where the rest is too narrow to read the
  # placeholder. Under one to three subtasks it takes the row after the last
  # one, in their column, at the same width (the field's width is set once,
  # from the frame: `picker_widths/1`), when its box fits under or above it.
  # Four fill the section (or page it), and it parks.
  defp section_row_place(frame, room, subtask_count) when subtask_count < @subtask_rows do
    {:subtasks, top} = lower_layout(frame.size.height)

    width =
      case parent_pick_place(frame) do
        {:beside_rows, px, _width} -> min(px - Theme.space(:sm) - 2, @parent_pick_max_w)
        _row_free -> min(room, @parent_pick_max_w)
      end

    y = if subtask_count == 0, do: top + 10, else: top + 10 + 26 * subtask_count + 4

    cond do
      width < @parent_pick_min_w -> nil
      subtask_count == 0 -> {0, y, width}
      section_box_rows_under(frame, y) >= 2 or box_fits_above?(y) -> {0, y, width}
      true -> nil
    end
  end

  defp section_row_place(_frame, _room, _subtask_count), do: nil

  # History's lines: two fewer when "+ blocked by…" has the row under them.
  defp history_shown(frame) do
    case blocker_pick_place(frame, 0) do
      {0, _y, _width} -> @history_shown - 2
      _foot_or_none -> @history_shown
    end
  end

  # Where "make subtask of…" and its candidates go, from the section's left
  # edge: past the subtask field and New subtask…, else past the 260-px
  # subtask rows, or nowhere when even that is too narrow for a useful field
  # (QA Q-025 piece c). At 1100×720 the pane is 530 wide, and the field was
  # parked: no pane route to give a TODO a parent there (QA B-191).
  defp parent_pick_place(frame) do
    room = frame.size.width - Theme.space(:lg) * 2

    cond do
      room - @parent_pick_x >= @parent_pick_min_w ->
        {:beside_button, @parent_pick_x, min(room - @parent_pick_x, @parent_pick_max_w)}

      room - @parent_pick_rows_x >= @parent_pick_min_w ->
        {:beside_rows, @parent_pick_rows_x, min(room - @parent_pick_rows_x, @parent_pick_max_w)}

      true ->
        nil
    end
  end

  defp picker_date(nil, _which), do: nil
  defp picker_date(todo, :due), do: todo |> Dates.due_date() |> Dates.to_date()
  defp picker_date(todo, :planned), do: todo |> Dates.planned_date() |> Dates.to_date()

  # Even the zero-width and nothing-selected branches draw the (parked)
  # pickers: Scenic diffs children by name, and a branch that omits them
  # stops their processes — the init-race crash all over again.
  defp render(%{frame: %{size: %{width: width}} = frame}) when width <= 0,
    do: frame |> prefix(nil, false) |> pickers(nil, false, frame)

  defp render(state) do
    case current_todo(state) do
      nil -> closed_or_missing(state)
      todo -> if state.view.editing?, do: editor(state, todo), else: viewer(state, todo)
    end
  end

  # The pane is a permanent layer, so with nothing selected it draws nothing
  # visible and the list shows through at full width. Only a TODO that was
  # open and then vanished gets the explanation.
  defp closed_or_missing(%{view: %{selected_uuid: nil}, frame: frame}),
    do: frame |> prefix(nil, false) |> pickers(nil, false, frame)

  defp closed_or_missing(%{frame: frame}), do: missing(frame)

  # A TODO can vanish underneath an open details pane — deleted here, or by
  # another memex client. Saying so beats rendering an empty shell. The ×
  # stays, or a mouse user's only way out is to open some other TODO (QA
  # B-040).
  defp missing(frame) do
    frame
    |> prefix(nil, false)
    |> Scenic.Primitives.text("This TODO is no longer here",
      font: Theme.font_name(),
      font_size: Theme.font_size(:body),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3}
    )
    |> close_button(frame)
    |> pickers(nil, false, frame)
  end

  defp viewer(%{frame: frame} = state, todo) do
    pad = Theme.space(:lg)
    width = frame.size.width - pad * 2

    frame
    |> prefix(todo, true)
    |> Scenic.Primitives.text(heading(todo.title || "Untitled", frame, pad),
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text),
      translate: {pad, 40}
    )
    |> parent_and_tags(state, todo, pad, 54, width)
    |> tiles(todo, pad, 84, width)
    |> Scenic.Primitives.text("Status",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, 156}
    )
    |> Dropdown.draw_control(dropdown_opts(state, :status_select, todo))
    |> Scenic.Primitives.text("Priority",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad + 190, 156}
    )
    |> Dropdown.draw_control(dropdown_opts(state, :priority_select, todo))
    |> body(state, todo, pad, @body_top, width, frame)
    |> lower_sections(todo, state, pad, frame)
    |> actions(todo, frame, pad)
    |> close_button(frame)
    # Near-last so an open calendar draws over the body and the timeline; the
    # dropdown overlay stays absolutely last per `Dropdown`'s contract.
    |> pickers(todo, true, frame, blocker_place(state))
    # After the pickers: from its own row (QA B-317) the box opens over the
    # subtask field, and the last thing drawn is the first one hit.
    |> blocker_choices_box(blocker_choices(state, todo), state, pad)
    |> Dropdown.draw_overlay(open_dropdown_opts(state, todo))
  end

  # Geometry for one of the pane's dropdowns, shared by the drawing and the
  # hit-testing so the two cannot drift apart.
  defp dropdown_opts(state, id, todo) do
    # The pane's left edge: the labels above and the date pickers below.
    pad = Theme.space(:lg)

    {x, width, items, selected} =
      case id do
        :status_select -> {pad, 170, Status.options(), todo.status}
        :priority_select -> priority_control(pad, Query.int_priority(todo))
      end

    [
      id: id,
      items: items,
      selected: selected,
      at: {x, 164},
      width: width,
      open?: state.open_dropdown == id,
      hover: state.hover,
      # The pane's graph is component-local — the renderizer translates it to
      # the frame's pin — so the scrim is pinned at the origin and only needs
      # the pane's size.
      frame: Widgex.Frame.new(%{pin: {0, 0}, size: state.frame.size.box}),
      # The pane is component-local, so the room below is its own height.
      direction: Dropdown.direction_for(164, length(items), state.frame.size.height)
    ]
  end

  # A priority off the ladder — flamelex's ran to 610, and another client can
  # write any integer — is still the TODO's priority: the card says "P144",
  # so the control does too, and the list holds it in rank order as the
  # current choice (QA B-134). The ladder offered is unchanged.
  defp priority_control(pad, current) do
    items =
      if is_integer(current) and not List.keymember?(@priorities, current, 1) do
        [none | ladder] = @priorities
        [none | Enum.sort_by([{"P#{current}", current} | ladder], &elem(&1, 1))]
      else
        @priorities
      end

    # As wide as Status and the Planned picker under it: at 150 the closed
    # box cut "P89 — someday" to "P89 — someda…" (QA B-341).
    {pad + 190, 170, items, current}
  end

  defp open_dropdown_opts(%{open_dropdown: nil}, _todo), do: nil
  defp open_dropdown_opts(state, todo), do: dropdown_opts(state, state.open_dropdown, todo)

  # Created, Modified (memelex leaves it nil until the first write), and the
  # two dates in the card's words: Due says overdue or today in the card's
  # colours, and a week plan reads as the week (QA B-080, Q-013).
  defp tiles(graph, todo, x, y, width) do
    tile_width = (width - Theme.space(:sm) * 3) / 4
    open? = todo.status not in ["done", "cancelled"]

    due? = Dates.due_date(todo) != nil
    text = Theme.color(:text)

    # The overdue colour goes on whichever date made the TODO overdue.
    {due_label, due_color, planned_color} =
      case Dates.cue(todo, open?) do
        {:overdue, _label} when due? -> {"Overdue", Theme.color(:overdue), text}
        {:overdue, _label} -> {"Due", text, Theme.color(:overdue)}
        {:today, _label} -> {"Due today", Theme.color(:accent), text}
        _later_or_none -> {"Due", text, text}
      end

    [
      {"Created", stamp(todo.created), text},
      {"Modified", stamp(todo.modified || todo.created), text},
      {due_label, Dates.due_date(todo) |> Dates.to_date() |> stamp(), due_color},
      Tuple.insert_at(planned_tile(Dates.planned_label(todo), tile_width), 2, planned_color)
    ]
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {{label, value, color}, index}, acc ->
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
        text_color: color
      })
    end)
  end

  # A week plan's "week of 2026-10-11" overruns a narrow tile's value line;
  # there "week of" moves up onto the label line, or replaces it.
  defp planned_tile(nil, _tile_width), do: {"Planned", "—"}

  defp planned_tile("week of " <> iso = label, tile_width) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    fits? = &(FontMetrics.width(&1, size, metrics) <= tile_width - Theme.space(:sm) * 2)

    [{"Planned", label}, {"Planned week of", iso}]
    |> Enum.find({"Week of", iso}, fn {line1, line2} -> fits?.(line1) and fits?.(line2) end)
  end

  defp planned_tile(label, _tile_width), do: {"Planned", label}

  defp stamp(nil), do: "—"

  defp stamp(value) do
    case Dates.to_date(value) do
      %Date{} = date -> Date.to_iso8601(date)
      _unparseable -> "—"
    end
  end

  defp body(graph, state, todo, x, y, width, frame) do
    {available, _lent} = description_room(state, todo, y, width, frame.size.height)
    lines = max(trunc((available - 20) / 20), 1)

    # The box's last lines go to "Blocked by", "Blocks" and "Linked from", at
    # its foot, as many as leave the description one line, in that order of
    # need (QA B-075 piece 4, B-275 piece 3a). A one-line box still takes
    # one: the small foot line fits 17 px under the description's, where a
    # 20 px pitch dropped it, and the link with its × (QA B-347). The lines
    # that still don't fit are named at the end of the last one drawn, with
    # their counts, rather than dropped without a word (QA B-348).
    {foot, dropped} = state |> foot_lines(todo) |> Enum.split(lines)

    # Longest first: `name_line/7` takes the first that fits.
    trailers =
      case length(dropped) do
        0 ->
          [""]

        count ->
          [
            "  + " <>
              Enum.map_join(dropped, ", ", fn {label, names} -> "#{label}: #{length(names)}" end),
            "  + #{count} more #{if count == 1, do: "line", else: "lines"}"
          ]
      end

    text_height = available - 20 * length(foot)
    foot_y = max(y + 8 + available - 10 - 20 * (length(foot) - 1), y + 45)
    # ...and the box grows the 3 px its last link's underline then needs.
    box_height =
      if foot == [], do: available, else: max(available, foot_y + 20 * (length(foot) - 1) - y - 2)

    graph
    |> Scenic.Primitives.text("Description",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, y}
    )
    |> kept_draft_note(state, x, y, width)
    |> Scenic.Primitives.rect({width, box_height},
      fill: Theme.color(:chrome),
      translate: {x, y + 8}
    )
    |> wrapped_text(
      description_runs(state, todo),
      x + Theme.space(:sm),
      y + 28,
      width,
      text_height
    )
    |> then(fn graph ->
      foot
      |> Enum.with_index()
      |> Enum.reduce(graph, fn {{label, names}, index}, acc ->
        name_line(
          acc,
          label,
          names,
          x + Theme.space(:sm),
          foot_y + 20 * index,
          width - Theme.space(:sm) * 2,
          if(index == length(foot) - 1, do: trailers, else: [""])
        )
      end)
    end)
  end

  # A kept Edit (`kept_draft?`) is named on the Description's label line,
  # right-aligned, in the warning colour, as the river's unsaved dot: the
  # box below shows what is stored, which after a death of the app can read
  # "(no description)" over a kept description (Merlinex M-675, F-573). The
  # longest wording that fits beside the label.
  defp kept_draft_note(graph, %{kept_draft?: false}, _x, _y, _width), do: graph

  defp kept_draft_note(graph, %{kept_draft?: true}, x, y, width) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    room = width - FontMetrics.width("Description", size, metrics) - Theme.space(:sm)

    case Enum.find(
           ["Unsaved Edit kept: press Edit to continue", "Unsaved Edit kept", "Edit kept"],
           &(FontMetrics.width(&1, size, metrics) <= room)
         ) do
      nil ->
        graph

      note ->
        Scenic.Primitives.text(graph, note,
          id: :kept_draft_note,
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(:warning),
          text_align: :right,
          translate: {x + width, y}
        )
    end
  end

  defp foot_lines(state, todo) do
    [
      {"Blocked by", blocker_names(state, todo)},
      {"Blocks", blocks_names(state, todo)},
      {"Linked from", linked_from_names(state, todo)}
    ]
    |> Enum.reject(fn {_label, names} -> names == [] end)
  end

  # Each name on a foot line as `{open_id, text, remove_id}`: `open_id` nil
  # draws it dimmed and inert, `remove_id` adds a × after it.
  defp linked_from_names(state, todo) do
    for source <- Links.linked_from(state.todos.all, todo),
        do: {{:linked_from, source.uuid}, source.title || "Untitled", nil}
  end

  # A deleted or missing blocker reads "(deleted TODO)" and keeps its ×, so
  # the link can still be removed (U-011).
  defp blocker_names(state, todo) do
    for {uuid, blocker} <- Blockers.blockers(state.todos.all, todo) do
      open = if blocker == :gone, do: nil, else: {:blocker_open, uuid}
      {open, blocker_label(blocker), {:blocker_remove, uuid}}
    end
  end

  # A finished blocker no longer counts toward "waiting on N", so the line
  # says so rather than read like an open one (QA B-320).
  defp blocker_label(%{status: status} = blocker) when status in ["done", "cancelled"],
    do: "#{blocker_text(blocker)} (#{status})"

  defp blocker_label(blocker), do: blocker_text(blocker)

  # A finished waiter no longer waits on it: marked the same way (QA B-370).
  defp blocks_names(state, todo) do
    for waiting <- Blockers.blocks(state.todos.all, todo.uuid),
        do: {{:blocks_open, waiting.uuid}, blocker_label(waiting), nil}
  end

  defp blocker_text(:gone), do: "(deleted TODO)"
  defp blocker_text(blocker), do: blocker.title || "Untitled"

  defp blocker_name(:gone), do: "a deleted TODO"
  defp blocker_name(blocker), do: "\"#{blocker_text(blocker)}\""

  # A labelled line of TODO names on the description box's foot ("Linked
  # from", QA B-075 piece 4; "Blocked by", "Blocks", B-275 piece 3a). Each
  # name is a link, with its pressable rect (a *shape*) under it; the names
  # that don't fit are counted, as the description's hidden lines are. A
  # name with a × is set off by a gap, not a comma, which read "tap × , …".
  # A trailer (the foot lines left out, QA B-348) ends the line, room kept:
  # the first of `trailers` that leaves the first name ten letters, and that
  # name, always drawn, gives way to it rather than push it out of the box
  # (an 800 px window).
  defp name_line(graph, label, names, x, y, width, trailers) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    measure = &FontMetrics.width(&1, size, metrics)
    total = length(names)
    sep = if Enum.any?(names, &elem(&1, 2)), do: " ", else: ", "
    [{_open, _text, first_remove} | _rest] = names

    first_room = fn trailer ->
      cross = if first_remove, do: size + 4, else: 0
      more = if total > 1, do: measure.("#{sep}+ #{total - 1} more"), else: 0
      width - measure.(label <> " ") - cross - more - measure.(trailer)
    end

    least = measure.("abcdefghij\u2026")
    trailer = Enum.find(trailers, List.last(trailers), &(first_room.(&1) >= least))
    trail = measure.(trailer)

    {graph, at, drawn} =
      names
      |> Enum.with_index()
      |> Enum.reduce_while(
        {small_text(graph, label, :text_muted, x, y), x + measure.(label), 0},
        fn {{open, text, remove}, index}, {acc, at, drawn} ->
          from = at + measure.(if index == 0, do: " ", else: sep)
          cross = if remove, do: size + 4, else: 0
          left = total - index - 1

          # The last name may take the rest of the line: a third, meant to
          # share it, cut a lone "Blocks Water the plan…" (QA B-381).
          room =
            cond do
              left == 0 ->
                max(x + width - from - cross - trail, if(index == 0, do: least, else: width / 3))

              index == 0 ->
                min(width / 3, max(first_room.(trailer), least))

              true ->
                width / 3
            end

          name = shortened(text, room, size, metrics)
          name_width = measure.(name)
          more = if left > 0, do: measure.("#{sep}+ #{left} more"), else: 0

          if index == 0 or from + name_width + cross + more + trail <= x + width do
            acc =
              if(index > 0 and sep == ", ",
                do: small_text(acc, ",", :text_muted, at, y),
                else: acc
              )
              |> linked_name(name, open, from, y, name_width)
              |> remove_cross(remove, from + name_width, y, cross)

            {:cont, {acc, from + name_width + cross, drawn + 1}}
          else
            {:halt, {acc, at, drawn}}
          end
        end
      )

    {graph, at} =
      case total - drawn do
        0 ->
          {graph, at}

        hidden ->
          more = "#{sep}+ #{hidden} more"
          {small_text(graph, more, :text_muted, at, y), at + measure.(more)}
      end

    # The renderer drops a run's leading spaces, so the trailer's gap is a
    # shift: "+ 1 more+ Linked from: 3" ran together (QA B-350).
    case String.trim_leading(trailer) do
      "" -> graph
      note -> small_text(graph, note, :text_muted, at + trail - measure.(note), y)
    end
  end

  defp linked_name(graph, name, nil, x, y, _width), do: small_text(graph, name, :text_muted, x, y)

  defp linked_name(graph, name, id, x, y, width) do
    size = Theme.font_size(:small)

    graph
    |> Scenic.Primitives.rect({width, size + 4},
      id: id,
      fill: Theme.color(:chrome),
      input: [:cursor_button],
      translate: {x, y - size}
    )
    |> small_text(name, :link, x, y)
    |> Scenic.Primitives.line({{x, y + 3}, {x + width, y + 3}}, stroke: {1, Theme.color(:link)})
  end

  defp remove_cross(graph, nil, _x, _y, _width), do: graph

  defp remove_cross(graph, id, x, y, width) do
    size = Theme.font_size(:small)

    graph
    |> Scenic.Primitives.rect({width, size + 4},
      id: id,
      fill: Theme.color(:chrome),
      input: [:cursor_button],
      translate: {x, y - size}
    )
    |> Scenic.Primitives.text("\u00d7",
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {x + width / 2, y}
    )
  end

  defp small_text(graph, text, color, x, y) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(color),
      translate: {x, y}
    )
  end

  # `FontMetrics.shorten/5` cuts at a character, so a cut just after a
  # space read "Pay …", a gap before the "…" (QA B-241, as `TodoCard`).
  defp close_gap(title, title), do: title
  defp close_gap(shortened, _title), do: String.replace(shortened, ~r/\s+…$/u, "…")

  # The parent picker's heading inside its box, 10 px in from each side as
  # its rows: the first form that fits, else the last cut with "…". At 960
  # the box is ~170 px and the whole heading ran across its right border
  # (QA F-045). The short form, "Parent — click one", is the pane's own
  # (T-166): New TODO's "Subtask of — click one" is one cell short of the
  # long form, so at 960 it was cut too and read "Subtask of — click…".
  defp pick_heading([last], width, size, metrics), do: shortened(last, width, size, metrics)

  defp pick_heading([heading | shorter], width, size, metrics) do
    if FontMetrics.width(heading, size, metrics) <= width,
      do: heading,
      else: pick_heading(shorter, width, size, metrics)
  end

  # `FontMetrics.shorten/5` keeps room for its "…" even when the text fits,
  # so text exactly as wide as its room lost its last letter (QA B-384).
  defp shortened(title, width, size, metrics) do
    fits? = FontMetrics.width(title, size, metrics) <= width

    case not fits? and FontMetrics.shorten(title, width, size, metrics, terminator: "…") do
      false -> title
      shortened when is_binary(shortened) -> close_gap(shortened, title)
      _unmeasurable -> String.slice(title, 0, 30)
    end
  end

  # A picker row's title. Cut at the row's edge, a long title listed for a
  # word deep inside it showed no sign of why it was listed, so a match past
  # the cut is shown from its word on, after a "…" (QA B-382).
  defp picker_title(title, query, width, size, metrics) do
    short = shortened(title, width, size, metrics)
    # The cut's "…" is not the title's.
    shown = String.length(short) - 1

    case Similar.match_span(query, title) do
      {at, len} when short != title and at + len > shown ->
        room = width - FontMetrics.width("…", size, metrics)
        "…" <> shortened(String.slice(title, at..-1//1), room, size, metrics)

      _shown_or_none ->
        short
    end
  end

  # A subtask's parent, "↳ <title>", on the tags' line ahead of the chips; a
  # press opens it, even one the filter hides (QA B-055, B-076 piece 2), and
  # the × after it detaches the TODO (piece 4). The ids are on rects under
  # the text, as a group is never hit-tested. A parent that is missing or
  # deleted draws nothing: the TODO reads as top-level.
  defp parent_and_tags(graph, state, todo, x, y, width) do
    case parent_of(state, todo) do
      nil ->
        TagsRow.draw(graph, %{tags: todo.tags, at: {x, y}, max_width: width})

      parent ->
        size = Theme.font_size(:small)
        %{metrics: metrics} = Theme.font(size)
        title = parent.title || "Untitled"

        # Whole when it fits: the cut keeps room for its "…" (QA B-384).
        label = "\u21b3 " <> shortened(title, width / 2, size, metrics)

        line_width = FontMetrics.width(label, size, metrics) + Theme.space(:sm)
        detach_x = x + line_width
        detach_width = size + 6
        tags_x = detach_x + detach_width + Theme.space(:sm)

        graph
        |> Scenic.Primitives.rect({line_width, size + 6},
          id: :open_parent,
          fill: Theme.color(:surface),
          input: [:cursor_button],
          translate: {x, y}
        )
        |> Scenic.Primitives.text(label,
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(:text_muted),
          translate: {x, y + size + 1}
        )
        |> Scenic.Primitives.rect({detach_width, size + 6},
          id: :detach_parent,
          fill: Theme.color(:surface),
          input: [:cursor_button],
          translate: {detach_x, y}
        )
        |> Scenic.Primitives.text("\u00d7",
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(:text_muted),
          text_align: :center,
          translate: {detach_x + detach_width / 2, y + size + 1}
        )
        |> TagsRow.draw(%{tags: todo.tags, at: {tags_x, y}, max_width: x + width - tags_x})
    end
  end

  # The description as `{text, style}` runs for `wrapped_text/6` (QA B-075
  # piece 2, INBOX U-007). A `[t](memex://uuid)` link draws as its target's
  # current title, so it follows a rename. A target that is gone or deleted
  # keeps the stored text, dimmed and inert. A uuid the store doesn't hold
  # but the memex linked is some other tidbit: drawn as a link, it only says
  # so when pressed. The app stores `""` for a description left empty or
  # cleared, and `has:description` counts a blank one as none: all say so
  # (QA B-450).
  defp description_runs(_state, %{data: nil}), do: [{"(no description)", :text}]

  defp description_runs(state, todo) do
    if is_binary(todo.data) and String.trim(todo.data) == "",
      do: [{"(no description)", :text}],
      else: link_runs(state, todo)
  end

  defp link_runs(state, todo) do
    Enum.map(Links.segments(todo.data), fn
      {:text, text} -> {text, :text}
      {:link, %{text: stored, uuid: uuid}} -> link_run(state, todo, stored, uuid)
    end)
  end

  defp link_run(state, todo, stored, uuid) do
    target = Enum.find(state.todos.all, &(&1.uuid == uuid))
    linked = Enum.find(todo.links || [], &(is_map(&1) and Map.get(&1, :uuid) == uuid))

    cond do
      target && not Map.get(target, :deleted?, false) ->
        {target.title || "Untitled", {:link, uuid}}

      # The memex still holds a deleted TODO's `mentions` record (B-261).
      MapSet.member?(state.todos.gone_links, uuid) ->
        {stored, :gone}

      is_nil(target) and is_map(linked) and is_binary(Map.get(linked, :title)) ->
        {linked.title, {:link, uuid}}

      true ->
        {stored, :gone}
    end
  end

  defp parent_of(state, todo) do
    case Subtasks.parent_uuid(todo) do
      nil -> nil
      uuid -> Enum.find(state.todos.all, &(&1.uuid == uuid))
    end
  end

  # The heading is ellipsised to the space left of the close button, as the
  # list row shortens it; whole, a long title ran under the × and off the
  # window (QA B-038). The editor still holds all of it.
  defp heading(title, frame, pad) do
    size = Theme.font_size(:heading)
    available = frame.size.width - pad - Theme.height(:control) - Theme.space(:md) * 2
    %{metrics: metrics} = Theme.font(size)
    # Whole when it fits: the cut keeps room for its "…" (QA B-384).
    fits? = FontMetrics.width(title, size, metrics) <= available

    case available > 0 and not fits? and
           FontMetrics.shorten(title, available, size, metrics, terminator: "…") do
      shortened when is_binary(shortened) -> close_gap(shortened, title)
      _fits_or_unmeasurable -> title
    end
  end

  # A plain reader, not an editor: the body is wrapped to the pane width and
  # clipped to the space available, and editing happens in the editor view.
  # What doesn't fit is counted on a muted last line, as the subtask list
  # does; a clean cut read as if the description ended there (QA B-033).
  # The text is inset by `space(:sm)` on both sides of the box. It wraps
  # styled runs a character at a time, so a link wraps with the words around
  # it, and each piece of a link on a line gets its own pressable rect (a
  # *shape*: a group is never hit-tested) under its text (QA B-075).
  defp wrapped_text(graph, runs, x, y, width, height) do
    chars_per_line = chars_per_line(width)
    max_lines = max(trunc((height - 20) / 20), 1)
    lines = wrapped_lines(runs, chars_per_line)

    shown = if length(lines) > max_lines, do: max_lines - 1, else: max_lines

    graph =
      lines
      |> Enum.take(shown)
      |> Enum.with_index()
      |> Enum.reduce(graph, fn {line, index}, acc -> draw_line(acc, line, x, y + index * 20) end)

    case length(lines) - shown do
      _hidden when shown == 0 ->
        first_line_and_count(graph, hd(lines), length(lines) - 1, x, y, chars_per_line)

      hidden when hidden > 0 ->
        Scenic.Primitives.text(graph, "+ #{hidden} more lines (e to edit)",
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x, y + shown * 20}
        )

      _none ->
        graph
    end
  end

  defp chars_per_line(width) do
    inner = width - Theme.space(:sm) * 2
    max(trunc(inner / (Theme.font_size(:body) * 0.6)), 10)
  end

  defp wrapped_lines(runs, chars_per_line) do
    runs
    |> Enum.flat_map(fn {text, style} -> Enum.map(String.graphemes(text), &{&1, style}) end)
    |> Enum.chunk_by(fn {char, _style} -> char in ["\n", "\r\n"] end)
    |> paragraphs()
    |> Enum.flat_map(&wrap_line(&1, chars_per_line))
  end

  # With room for one line only, the counted marker took that line and the
  # box told nothing about the TODO (QA B-207): the first line is drawn, cut
  # to leave room for the count after it.
  defp first_line_and_count(graph, line, rest, x, y, chars_per_line) do
    marker = "\u2026 +#{rest} more #{if rest == 1, do: "line", else: "lines"}"
    size = Theme.font_size(:body)
    %{metrics: metrics} = Theme.font(size)

    marker_w =
      FontMetrics.width(
        marker,
        Theme.font_size(:small),
        Theme.font(Theme.font_size(:small)).metrics
      )

    room = chars_per_line - ceil(marker_w / (size * 0.6)) - 1

    cut =
      line
      |> Enum.take(max(room, 0))
      |> Enum.reverse()
      |> Enum.drop_while(fn {char, _style} -> char == " " end)
      |> Enum.reverse()

    width = FontMetrics.width(Enum.map_join(cut, fn {char, _style} -> char end), size, metrics)

    graph
    |> draw_line(cut, x, y)
    |> Scenic.Primitives.text(marker,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x + width + 2, y}
    )
  end

  # `chunk_by` leaves runs of line breaks between the paragraphs; n breaks in
  # a row stand for n - 1 empty paragraphs.
  defp paragraphs(chunks) do
    {paragraphs, last} =
      Enum.reduce(chunks, {[], []}, fn
        [{char, _style} | _rest] = breaks, {acc, current} when char in ["\n", "\r\n"] ->
          {List.duplicate([], length(breaks) - 1) ++ [current | acc], []}

        chars, {acc, _current} ->
          {acc, chars}
      end)

    Enum.reverse([last | paragraphs])
  end

  defp draw_line(graph, line, x, y) do
    size = Theme.font_size(:body)
    %{metrics: metrics} = Theme.font(size)

    line
    |> Enum.chunk_by(fn {_char, style} -> style end)
    |> Enum.reduce({graph, x}, fn [{_char, style} | _rest] = run, {acc, at} ->
      text = Enum.map_join(run, fn {char, _style} -> char end)
      # A text primitive drops its leading spaces, so "tap" + " and" drew
      # as "tapand": the run starts after them instead.
      shown = String.trim_leading(text, " ")

      lead =
        FontMetrics.width(
          String.duplicate(" ", String.length(text) - String.length(shown)),
          size,
          metrics
        )

      shown_width = FontMetrics.width(shown, size, metrics)
      {draw_run(acc, shown, style, at + lead, y, shown_width), at + lead + shown_width}
    end)
    |> elem(0)
  end

  defp draw_run(graph, text, {:link, uuid}, x, y, width) do
    size = Theme.font_size(:body)

    graph
    |> Scenic.Primitives.rect({width, size + 4},
      id: {:description_link, uuid},
      fill: Theme.color(:chrome),
      input: [:cursor_button],
      translate: {x, y - size}
    )
    |> Scenic.Primitives.text(text,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:link),
      translate: {x, y}
    )
    |> Scenic.Primitives.line({{x, y + 3}, {x + width, y + 3}}, stroke: {1, Theme.color(:link)})
  end

  defp draw_run(graph, text, style, x, y, _width) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:body),
      fill: Theme.color(if style == :gone, do: :text_muted, else: :text),
      translate: {x, y}
    )
  end

  # Words are split at spaces, each remembering the space before it (with
  # that space's style, so a space inside a link stays part of the link).
  # Only the space a line breaks at is dropped, so a paragraph's leading
  # spaces stay as its indent.
  defp wrap_line([], _width), do: [[]]

  defp wrap_line(chars, width) do
    chars
    |> words()
    |> Enum.flat_map(&break_word(&1, width))
    |> Enum.reduce([[]], fn {space, word}, [current | rest] ->
      if length(current) + length(space) + length(word) <= width,
        do: [current ++ space ++ word | rest],
        else: [word, current | rest]
    end)
    |> Enum.reverse()
  end

  defp words(chars) do
    {words, word, space} =
      Enum.reduce(chars, {[], [], []}, fn
        {" ", _style} = char, {acc, word, space} ->
          {[{space, Enum.reverse(word)} | acc], [], [char]}

        char, {acc, word, space} ->
          {acc, [char | word], space}
      end)

    Enum.reverse([{space, Enum.reverse(word)} | words])
  end

  # A word wider than the line is broken across lines; whole, it ran out of
  # the box and off the window (QA B-034).
  defp break_word({space, word}, width) do
    if length(word) <= width do
      [{space, word}]
    else
      [first | rest] = Enum.chunk_every(word, width)
      [{space, first} | Enum.map(rest, &{[], &1})]
    end
  end

  # With History left out, the Subtasks section starts 110 px lower than the
  # 350 px reserve assumes: the description takes that room down to the
  # same 20 px above it. In a 1366×768 window the box held one line, "+3
  # more lines", over 100 px of empty pane (QA B-410).
  defp body_height(height, y) do
    case lower_layout(height) do
      {:subtasks, top} -> max(top - 20 - y, min_body_height(height, y))
      _layout -> min_body_height(height, y)
    end
  end

  defp min_body_height(height, y), do: max(height - y - 350, 40)

  # An empty Subtasks section (no subtasks, no "make subtask of…" choices
  # open) lends the box the room its rows would take, down to just above the
  # subtask field, and its heading moves down by what the box took. From
  # 788 px tall History is drawn and the box kept its reserve: at 1280×800 a
  # two-line description showed one line, "… +1 more line", over 130 px of
  # empty pane (QA F-002, T-62). The box grows only as far as its text and
  # foot lines need, so a short description moves nothing.
  # Returns `{box room, px lent}`.
  defp description_room(state, todo, y, width, height) do
    base = body_height(height, y)

    with {_sections, _top} <- lower_layout(height),
         [] <- children_of(state, todo),
         nil <- parent_choices(state, todo),
         false <- section_row_taken?(state) do
      text_lines = length(wrapped_lines(description_runs(state, todo), chars_per_line(width)))
      needed = 20 * (text_lines + 1 + length(foot_lines(state, todo)))
      available = max(base, min(needed, base + @lent_subtask_room))
      {available, available - base}
    else
      _no_room -> {base, 0}
    end
  end

  # "+ blocked by…" on the section's first row keeps the room the box would
  # borrow: lent, the text ran under the field (T-121).
  defp section_row_taken?(state) do
    case {lower_layout(state.frame.size.height), blocker_place(state)} do
      {{:subtasks, top}, {0, y, _width}} -> y == top + 10
      _other -> false
    end
  end

  # Subtasks and History are anchored to the pane's bottom and everything
  # else to its top, so in a short window they were drawn over Status and the
  # subtask field took its clicks (QA B-035). They are now left out when they
  # would cross the description — History first, as the least used — and a
  # muted note says the subtasks are hidden.
  defp lower_layout(height) do
    body_bottom = @body_top + 8 + min_body_height(height, @body_top)

    cond do
      height - 330 >= body_bottom + 12 -> {:subtasks_and_history, height - 330}
      height - 220 >= body_bottom + 12 -> {:subtasks, height - 220}
      true -> :hidden
    end
  end

  defp lower_sections(graph, todo, state, x, frame) do
    children = children_of(state, todo)
    width = frame.size.width - x * 2
    {_room, lent} = description_room(state, todo, @body_top, width, frame.size.height)

    case lower_layout(frame.size.height) do
      {:subtasks_and_history, top} ->
        graph
        |> subtasks_section(todo, children, state, x, top, lent)
        |> timeline(todo, state, x, frame)

      # History went without a word, while dropped subtasks were named (QA
      # B-159).
      {:subtasks, top} ->
        graph = subtasks_section(graph, todo, children, state, x, top, lent)

        case unseen_blocker_choices(state, todo) do
          [_ | _] = choices ->
            unseen_pick_note(graph, choices, "Enter adds blocked by: ", x, frame)

          _none when state.frame.size.width - 2 * x >= @parent_pick_min_w ->
            # It names the placeholder the user knows (T-121's design answer).
            if blocker_place(state) == nil,
              do: hidden_note(graph, "history, + blocked by… hidden: window too short", x, frame),
              else: hidden_note(graph, "history hidden: window too short", x, frame)

          _none ->
            hidden_note(graph, "history hidden: window too short", x, frame)
        end

      :hidden ->
        case {state.view.focus == :parent_pick and parent_choices(state, todo),
              unseen_blocker_choices(state, todo)} do
          {[_ | _] = choices, _} ->
            unseen_pick_note(graph, choices, "Enter moves under: ", x, frame)

          {_, [_ | _] = choices} ->
            unseen_pick_note(graph, choices, "Enter adds blocked by: ", x, frame)

          _none ->
            hidden_note(graph, subtasks_hidden(length(children)), x, frame)
        end
    end
  end

  # A shrink that parks "+ blocked by…" leaves it the keyboard too, and its
  # Enter still links the first candidate (QA B-318, as B-213).
  defp unseen_blocker_choices(state, todo) do
    if state.view.focus == :blocker_pick and blocker_place(state) == nil,
      do: blocker_choices(state, todo),
      else: nil
  end

  # A shrink that hides the row leaves "make subtask of…" the keyboard, and
  # its Enter still moves the TODO under the first candidate: the line names
  # that TODO instead of the hidden subtasks (QA B-213, as B-211 in the
  # dialog).
  defp unseen_pick_note(graph, [first | rest], prefix, x, frame) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    measure = &FontMetrics.width(&1, size, metrics)
    title = first.title || "Untitled"

    # Clear of the "Description" label at the line's left.
    room = frame.size.width - x * 2 - Theme.space(:md) - measure.("Description" <> prefix)

    # The title is what Enter acts on: the count gives way first, as "Bulk
    # ro… (+3 more)" named none of them.
    more = " (+#{length(rest)} more)"
    more = if rest != [] and measure.(title <> more) <= room, do: more, else: ""

    Scenic.Primitives.text(
      graph,
      prefix <> shortened(title, room - measure.(more), size, metrics) <> more,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:accent),
      text_align: :right,
      translate: {frame.size.width - x, @body_top}
    )
  end

  defp subtasks_hidden(0), do: "subtasks hidden: window too short"
  defp subtasks_hidden(1), do: "1 subtask hidden: window too short"
  defp subtasks_hidden(count), do: "#{count} subtasks hidden: window too short"

  # Right-aligned on the "Description" label's line; a note too long to
  # clear the label by `space(:sm)` says only that something is hidden, as
  # at 960 the longer one ran into it ("Descriptionhistory and…", T-121).
  defp hidden_note(graph, note, x, frame) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    measure = &FontMetrics.width(&1, size, metrics)
    room = frame.size.width - x * 2 - Theme.space(:sm) - measure.("Description")
    note = if measure.(note) <= room, do: note, else: "hidden: window too short"

    Scenic.Primitives.text(graph, note,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :right,
      translate: {frame.size.width - x, @body_top}
    )
  end

  # The Subtasks section — where flamelex drew its "No sub-tasks" placeholder
  # tile for four years. Children are ordinary TODOs read through
  # `Core.Subtasks` (the meta spelling); the checkbox completes one, the
  # title opens it, and the persistent field underneath creates one.
  # `lent` is what the description took from an empty section: only the
  # heading moves down by it; the field and its button stay put (T-62).
  defp subtasks_section(graph, todo, children, state, x, top, lent) do
    offset = subtask_offset(length(children), state.subtask_offset)

    header =
      case Subtasks.progress(state.todos.all, todo.uuid) do
        nil -> "Subtasks"
        {done, total} -> "Subtasks  #{done} of #{total} done"
      end

    graph
    |> Scenic.Primitives.text(header,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, top + lent}
    )
    |> subtask_wheel(length(children), x, top + 10)
    |> subtask_rows(children |> Enum.drop(offset) |> Enum.take(@subtask_rows), x, top + 10)
    |> subtask_pager(length(children), offset, x, top + 10)
    # Beside the subtask field, which `pickers/4` puts at `top + 134`. An
    # 800 px window's pane has 360 px inside its margins, not the 380 the
    # field and a 130 px button take: the button narrows, as its ≈101 px
    # label still fits, rather than run to the window's edge (QA B-353).
    |> Button.draw(
      id: :new_subtask,
      label: "New subtask…",
      at: {x + 250, top + 134},
      width: min(130, state.frame.size.width - 2 * x - 250),
      height: Theme.height(:control)
    )
    |> parent_choices_box(parent_choices(state, todo), state, x, top)
  end

  # The TODOs "make subtask of…" could hang this one off, matched by title
  # as the New TODO dialog's field does (QA Q-025 piece c). Four fit between
  # the section's heading and the field.
  defp parent_choices(%{parent_query: query} = state, todo) do
    if String.length(String.trim(query)) >= 3,
      do: Subtasks.parent_candidates(state.todos.all, todo.uuid, query, limit: 4),
      else: nil
  end

  defp blocker_choices(%{blocker_query: query} = state, todo) do
    if String.length(String.trim(query)) >= 3,
      do: Blockers.blocker_candidates(state.todos.all, todo.uuid, query, limit: 4),
      else: nil
  end

  # Above the foot's field, over History's last lines while it is open, as
  # "make subtask of…" draws its rows over the subtasks.
  defp blocker_choices_box(graph, nil, _state, _x), do: graph

  defp blocker_choices_box(graph, choices, state, pad) do
    case blocker_place(state) do
      nil ->
        graph

      {field_x, field_y, width} ->
        size = Theme.font_size(:small)
        heading = if choices == [], do: "No TODO matches", else: "Blocked by \u2014 click"
        {choices, top} = blocker_box_rows(choices, state.frame, field_y)
        height = 24 + length(choices) * @parent_pick_row_h
        top = top || field_y - 4 - height
        x = pad + field_x

        graph
        |> Scenic.Primitives.rect({width, height},
          id: :blocker_pick_box,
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
          choices
          |> Enum.with_index()
          |> Enum.zip(@blocker_pick_ids)
          |> Enum.reduce(g, fn {{todo, index}, id}, acc ->
            row_y = top + 24 + index * @parent_pick_row_h

            acc
            |> Scenic.Primitives.rect({width - 4, @parent_pick_row_h - 2},
              id: id,
              fill: Theme.color(:surface_raised),
              input: [:cursor_button],
              translate: {x + 2, row_y}
            )
            |> Scenic.Primitives.text(
              picker_title(
                todo.title || "Untitled",
                state.blocker_query,
                width - 20,
                size,
                Theme.font(size).metrics
              ),
              font: Theme.font_name(),
              font_size: size,
              fill: Theme.color(:text),
              translate: {x + 10, row_y + 17}
            )
          end)
        end)
    end
  end

  # The `[[query` still open in the description the editor holds, if any.
  # Only while the description has the keyboard: a box left up after Tab
  # covered the tag band, and its rows still linked from the Tags field
  # (QA B-200).
  defp live_link_query(%{
         view: %{editing?: true},
         editor_field: :description_editor,
         link_query: %{text: text} = found,
         draft: draft
       })
       when is_map(draft) do
    if Map.get(draft, :description) == text, do: found, else: nil
  end

  defp live_link_query(_state), do: nil

  # Links can point at any TODO but this one; three letters first, as the
  # New TODO dialog's duplicate list waits for (`Core.Similar`).
  defp link_choices(state, todo, %{query: query}) do
    if String.length(String.trim(query)) >= 3,
      do: Links.candidates(state.todos.all, todo.uuid, query),
      else: nil
  end

  # The `[[` box's heading, inside its border: a long query that matches
  # nothing is shortened inside its quotes (QA B-266).
  defp link_heading(nil, _query, width, size),
    do:
      shortened(
        "Link a TODO: type 3+ letters of its title",
        width,
        size,
        Theme.font(size).metrics
      )

  defp link_heading([], query, width, size) do
    %{metrics: metrics} = Theme.font(size)
    room = width - FontMetrics.width(~s(No TODO matches ""), size, metrics)
    ~s(No TODO matches "#{shortened(String.trim(query), room, size, metrics)}")
  end

  defp link_heading(_some, _query, width, size),
    do: shortened("Link to — click", width, size, Theme.font(size).metrics)

  # The editor's Tags row, under the description, which gives up its height.
  defp editor_tags_y(frame),
    do: 96 + max(frame.size.height - 240 - @editor_tags_h, 80) + 28

  # The picker's rows: as many matches as fit above the window's foot, under
  # the Tags field.
  defp link_rows(state, todo, found) do
    top = editor_tags_y(state.frame) + editor_tag_geometry(state).band_dy
    fit = max(div(state.frame.size.height - top - 34, @parent_pick_row_h), 1)
    Enum.take(link_choices(state, todo, found) || [], fit)
  end

  # Another client's write can change what the `[[` picker offers while the
  # description is typed into. Undrawn, a press or Enter took whatever TODO
  # now sat at the drawn row's number, one never shown (QA B-390). So the
  # picker is redrawn, its lit row following its TODO, or back to the first
  # when that TODO is no longer offered.
  defp redraw_link_rows(scene, old, state) do
    with %{} = found <- live_link_query(state),
         %Memelex.TidBit{} = todo <- current_todo(state),
         old_rows = link_rows(old, todo, found),
         rows = link_rows(state, todo, found),
         true <- rows != old_rows do
      lit = Enum.at(old_rows, min(old.link_highlight, length(old_rows) - 1))
      highlight = Enum.find_index(rows, &(lit != nil and &1.uuid == lit.uuid)) || 0
      rerender(scene, %{state | link_highlight: highlight})
    else
      _unchanged -> assign(scene, state: state)
    end
  end

  # Under the Tags field, where the tag band opens (only one of the two fields
  # types at a time): a heading, then one pressable row a match, as many as
  # fit above the window's foot. Not over a field: a TextField takes every
  # press inside its bounds, whatever is drawn on top.
  defp link_choices_box(graph, state, todo, x, top, room) do
    case live_link_query(state) do
      nil ->
        graph

      found ->
        choices = link_choices(state, todo, found)
        size = Theme.font_size(:small)
        width = min(@link_pick_w, room)

        heading = link_heading(choices, found.query, width - 20, size)

        rows = link_rows(state, todo, found)
        lit = min(state.link_highlight, length(rows) - 1)
        height = 24 + length(rows) * @parent_pick_row_h + 4

        # Pressable, so a press on the heading, the foot or between two rows
        # stops here: in a short window the box reaches over Cancel and Save,
        # and its foot pressed Cancel, draft and all (QA B-209).
        graph
        |> Scenic.Primitives.rect({width, height},
          id: :link_pick_box,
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
          rows
          |> Enum.with_index()
          |> Enum.zip(@link_pick_ids)
          |> Enum.reduce(g, fn {{choice, index}, id}, acc ->
            row_y = top + 24 + index * @parent_pick_row_h
            lit? = index == lit

            acc
            |> Scenic.Primitives.rect({width - 4, @parent_pick_row_h - 2},
              id: id,
              fill: Theme.color(if lit?, do: :cursor, else: :surface_raised),
              stroke: {1, Theme.color(if lit?, do: :accent, else: :surface_raised)},
              input: [:cursor_button],
              translate: {x + 2, row_y}
            )
            |> Scenic.Primitives.text(
              picker_title(
                choice.title || "Untitled",
                found.query,
                width - 20,
                size,
                Theme.font(size).metrics
              ),
              font: Theme.font_name(),
              font_size: size,
              fill: Theme.color(:text),
              translate: {x + 10, row_y + 17}
            )
          end)
        end)
    end
  end

  defp parent_choices_box(graph, nil, _state, _x, _section_top), do: graph

  defp parent_choices_box(graph, choices, state, x, section_top) do
    case parent_pick_place(state.frame) do
      nil ->
        graph

      {place, px, width} ->
        size = Theme.font_size(:small)
        metrics = Theme.font(size).metrics

        heading =
          if choices == [],
            do: "No TODO matches",
            else:
              pick_heading(
                ["Make subtask of \u2014 click", "Parent \u2014 click one"],
                width - 20,
                size,
                metrics
              )

        # A 2-px foot, as the rows' gaps and side margins: with a 4-px one,
        # four rows under the field ended 2 px into Delete (QA B-194).
        height = 24 + length(choices) * @parent_pick_row_h

        # Above the field, which is at `section_top + 134`; under it when it
        # sits beside the first subtask row, where nothing is above it. Four
        # rows then end just over History's heading, or, with History
        # hidden, 2 px over Delete.
        top =
          case place do
            :beside_button -> section_top + 130 - height
            :beside_rows -> section_top + 10 + Theme.height(:control) + 4
          end

        x = x + px

        # Pressable, so a press on the heading or between two rows stops
        # here rather than on New subtask… drawn under it (QA B-194).
        graph
        |> Scenic.Primitives.rect({width, height},
          id: :parent_pick_box,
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
          choices
          |> Enum.with_index()
          |> Enum.zip(@parent_pick_ids)
          |> Enum.reduce(g, fn {{todo, index}, id}, acc ->
            row_y = top + 24 + index * @parent_pick_row_h

            acc
            |> Scenic.Primitives.rect({width - 4, @parent_pick_row_h - 2},
              id: id,
              fill: Theme.color(:surface_raised),
              input: [:cursor_button],
              translate: {x + 2, row_y}
            )
            |> Scenic.Primitives.text(
              picker_title(
                todo.title || "Untitled",
                state.parent_query,
                width - 20,
                size,
                Theme.font(size).metrics
              ),
              font: Theme.font_name(),
              font_size: size,
              fill: Theme.color(:text),
              translate: {x + 10, row_y + 17}
            )
          end)
        end)
    end
  end

  # Under the rows and the pager line, when there is more than one window:
  # the wheel moves it a row a notch. Without it the 53rd of 53 children was
  # thirteen clicks on "+ N more" away (QA B-107). Only `:cursor_scroll`, so
  # presses still reach the rows drawn over it.
  defp subtask_wheel(graph, count, _x, _top) when count <= @subtask_rows, do: graph

  defp subtask_wheel(graph, _count, x, top) do
    Scenic.Primitives.rect(graph, {260, @subtask_rows * 26 + 22},
      id: :subtask_wheel,
      fill: :clear,
      input: [:cursor_scroll],
      translate: {x, top}
    )
  end

  # The first child shown, kept so that the window is always full when the
  # children run past it.
  defp subtask_offset(count, offset), do: offset |> min(count - @subtask_rows) |> max(0)

  defp page_subtasks(scene, step) do
    state = scene.assigns.state

    case current_todo(state) do
      %Memelex.TidBit{} = todo ->
        count = length(children_of(state, todo))
        offset = subtask_offset(count, state.subtask_offset + step)
        rerender(scene, %{state | subtask_offset: offset})

      nil ->
        scene
    end
  end

  # A subtask just added is moved into the window as soon as the snapshot
  # holding it arrives: before, a fifth child was added out of sight.
  defp reveal_subtask(%{subtask_reveal: title} = state) when is_binary(title) do
    with %Memelex.TidBit{} = todo <- current_todo(state),
         children = children_of(state, todo),
         index when is_integer(index) <- last_index(children, &(&1.title == title)) do
      offset =
        cond do
          index < state.subtask_offset -> index
          index >= state.subtask_offset + @subtask_rows -> index - @subtask_rows + 1
          true -> state.subtask_offset
        end

      %{state | subtask_offset: subtask_offset(length(children), offset), subtask_reveal: nil}
    else
      _not_arrived_yet -> state
    end
  end

  defp reveal_subtask(state), do: state

  # In the order they were added. The collection comes back most recently
  # modified last, so ticking a child moved it to the bottom of the rows, out
  # from under the pointer and out of a paged window (QA B-053). The one
  # reference to `Subtasks.children`: the boundary compiler counts each call
  # site (QA B-003).
  defp children_of(state, todo) do
    state.todos.all
    |> Subtasks.children(todo.uuid)
    |> Enum.sort_by(&to_string(&1.created))
  end

  defp last_index(list, fun) do
    case list |> Enum.reverse() |> Enum.find_index(fun) do
      nil -> nil
      from_end -> length(list) - 1 - from_end
    end
  end

  defp subtask_rows(graph, children, x, top) do
    children
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {child, index}, acc ->
      y = top + index * 26
      # A cancelled child is finished too: "N of M done" leaves it out (QA
      # Q-029), so it must not look open; it wears its status grey (B-259).
      done? = child.status in ["done", "cancelled"]

      acc
      |> Scenic.Primitives.rect({14, 14},
        id: {:subtask_check, child.uuid},
        fill: if(done?, do: Theme.status_color(child.status), else: Theme.color(:surface_raised)),
        stroke: subtask_box_stroke(child.status),
        input: [:cursor_button],
        translate: {x, y + 6}
      )
      |> Scenic.Primitives.rect({240, 22},
        id: {:subtask_open, child.uuid},
        fill: Theme.color(:surface),
        input: [:cursor_button],
        translate: {x + 20, y + 2}
      )
      |> Scenic.Primitives.text(subtask_title(child.title || "Untitled"),
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: if(done?, do: Theme.color(:text_muted), else: Theme.color(:text)),
        translate: {x + 24, y + 17}
      )
    end)
  end

  # An open child under way or stuck edges its box in the status colour the
  # list's accent bar and dot give it; an untriaged one keeps the plain
  # border (QA B-260).
  defp subtask_box_stroke(status) when status in ["in_progress", "blocked"],
    do: {2, Theme.status_color(status)}

  defp subtask_box_stroke(_status), do: {1, Theme.color(:border)}

  # Shortened to the 240px title strip with a "…", as the heading is: a plain
  # 30-character cut read as the whole title (QA B-053).
  defp subtask_title(title) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    # Whole when it fits: the cut keeps room for its "…" (QA B-384).
    shortened(title, 232, size, metrics)
  end

  # Under the rows: "N earlier" pages back and "+ N more" forward, in that
  # order, as a pager reads; forward used to come first (QA B-108). Each is
  # a rect with the id, as a group is never hit-tested; drawn as text only,
  # the line was inert (QA B-053).
  defp subtask_pager(graph, count, offset, x, top) do
    y = top + @subtask_rows * 26
    below = count - offset - @subtask_rows

    graph
    |> pager_link(:subtask_less, offset > 0, "#{offset} earlier", x + 20, y)
    |> pager_link(:subtask_more, below > 0, "+ #{below} more", x + 140, y)
  end

  defp pager_link(graph, _id, false, _label, _x, _y), do: graph

  defp pager_link(graph, id, true, label, x, y) do
    graph
    |> Scenic.Primitives.rect({100, 18},
      id: id,
      fill: Theme.color(:surface),
      input: [:cursor_button],
      translate: {x - 4, y + 2}
    )
    |> Scenic.Primitives.text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:accent),
      translate: {x, y + 16}
    )
  end

  defp timeline(graph, todo, state, x, frame) do
    {entries, newer, older} = History.page(todo, state.history_offset, history_shown(frame))
    y = frame.size.height - 150

    graph =
      Scenic.Primitives.text(graph, "History",
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text_muted),
        translate: {x, y}
      )

    graph = timeline_entries(graph, entries, x, y + 18, frame.size.width - x * 2)

    cond do
      entries == [] ->
        Scenic.Primitives.text(graph, "nothing recorded yet",
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {x, y + 18}
        )

      true ->
        # Pressable, as the subtask pager is: drawn as muted text, "+ N
        # earlier" was inert and nothing could show the older entries (QA
        # B-158). Newer first, as a newest-first list reads.
        pager_y = y + 2 + length(entries) * 16

        graph
        |> pager_link(:history_newer, newer > 0, "#{newer} newer", x, pager_y)
        |> pager_link(:history_earlier, older > 0, "+ #{older} earlier", x + 120, pager_y)
    end
  end

  # A new entry for the open TODO is most often the edit just made. Paged
  # back, the timeline slid by one and hid it behind "1 newer" (QA B-158).
  defp newest_history_on_growth(%{history_offset: 0} = state, _old), do: state

  defp newest_history_on_growth(state, old) do
    if history_count(current_todo(state)) > history_count(current_todo(old)),
      do: %{state | history_offset: 0},
      else: state
  end

  defp history_count(%Memelex.TidBit{} = todo), do: length(History.entries(todo))
  defp history_count(nil), do: 0

  defp page_history(scene, step) do
    state = scene.assigns.state

    case current_todo(state) do
      %Memelex.TidBit{} = todo ->
        {_entries, offset, _older} =
          History.page(todo, state.history_offset + step, history_shown(state.frame))

        rerender(scene, %{state | history_offset: offset})

      nil ->
        scene
    end
  end

  defp timeline_entries(graph, entries, x, y, width) do
    entries
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {entry, index}, acc ->
      label = [History.stamp(entry), entry.text] |> Enum.reject(&is_nil/1) |> Enum.join("  ")

      Scenic.Primitives.text(acc, timeline_line(label, width),
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text),
        translate: {x, y + index * 16}
      )
    end)
  end

  # Ellipsised to the pane's width, as the heading is: a plain 60-character
  # cut ended a long rename mid-word, with room to spare (QA B-084). Its
  # quoted titles are shortened first, longest first: cut as a whole, a
  # rename from a long title never showed the new one (QA B-361).
  defp timeline_line(label, width) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    fitted =
      if width > 0,
        do:
          label
          |> drop_inner_uuids(width, size, metrics)
          |> fit_quoted(width, size, metrics, 3)
          |> drop_unreadable_uuid(width, size, metrics),
        else: label

    # `FontMetrics.shorten/5` keeps room for its "…" even when the text fits,
    # so a line fitted to within that of the edge was cut again: `to
    # "Superca……`, its closing quote gone (QA B-383).
    cond do
      width <= 0 ->
        String.slice(label, 0, 60)

      FontMetrics.width(fitted, size, metrics) <= width ->
        fitted

      true ->
        case FontMetrics.shorten(fitted, width, size, metrics, terminator: "…") do
          shortened when is_binary(shortened) -> close_gap(shortened, label)
          _unmeasurable -> String.slice(label, 0, 60)
        end
    end
  end

  # A move between parents names two TODOs, each with its uuid, and the old
  # parent's sits between the names: shortening them left it there, and the
  # edge cut everything after it, the new parent included (QA B-378). A
  # line too wide drops every uuid but the last, which the edge cuts. A
  # parent named by its bare uuid, as lines written before QA B-379 name a
  # deleted one, keeps the uuid's first 8 hex: it is all the name there is.
  defp drop_inner_uuids(label, width, size, metrics) do
    if FontMetrics.width(label, size, metrics) > width do
      label
      |> String.replace(~r/ \([0-9a-f]{8}-[0-9a-f-]{27,}\)(?=.)/, "")
      |> String.replace(
        ~r/(?<![(0-9a-f-])([0-9a-f]{8})-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?=.)/,
        "\\1…"
      )
    else
      label
    end
  end

  # The edge cuts a link line's uuid first (QA B-364), but once a name is
  # shortened to fit without it the cut leaves the uuid nothing but "…":
  # `"Plan the cobalt expedition…"…` or `…" (…` (QA B-386). A uuid shorter
  # than its first 8 hex says nothing, so the line drops it.
  defp drop_unreadable_uuid(label, width, size, metrics) do
    case Regex.run(~r/ \(([0-9a-f]{8})-[0-9a-f-]{27,}\)$/, label) do
      [uuid, hex] ->
        bare = String.replace_suffix(label, uuid, "")
        readable = bare <> " (" <> hex <> "…"
        if FontMetrics.width(readable, size, metrics) > width, do: bare, else: label

      nil ->
        label
    end
  end

  defp fit_quoted(label, _width, _size, _metrics, 0), do: label

  # A link line ends in its TODO's uuid, in parentheses: the edge cuts that
  # first, so a name is shortened only when it doesn't fit without it (QA
  # B-364: "Blocked by: + "Plan th…" (649f20f2-e72a-408b…").
  defp fit_quoted(label, width, size, metrics, tries) do
    measured = Regex.replace(~r/ \([0-9a-f]{8}-[0-9a-f-]{27,}\)$/, label, "")
    over = FontMetrics.width(measured, size, metrics) - width
    quoted = ~r/"([^"]+)"/ |> Regex.scan(label, capture: :all_but_first) |> List.flatten()
    longest = Enum.max_by(quoted, &String.length/1, fn -> nil end)

    if over > 0 and longest != nil do
      floor = FontMetrics.width(String.slice(longest, 0, 8) <> "…", size, metrics)
      # A quote and an ellipsis of slack: measured whole, the line came out
      # a hair wider than its parts, and the last cut took the closing quote.
      slack = FontMetrics.width("\"…", size, metrics)
      room = max(FontMetrics.width(longest, size, metrics) - over - slack, floor)
      short = shortened(longest, room, size, metrics)

      if short == longest,
        do: label,
        else:
          label
          |> String.replace(~s("#{longest}"), ~s("#{short}"), global: false)
          |> fit_quoted(width, size, metrics, tries - 1)
    else
      label
    end
  end

  defp actions(graph, todo, frame, pad) do
    y = frame.size.height - Theme.height(:control) - Theme.space(:md)
    control_h = Theme.height(:control)
    done? = todo.status == "done"

    graph
    |> Button.draw(
      id: :complete_todo,
      label: if(done?, do: "Reopen", else: "Complete"),
      at: {pad, y},
      width: 110,
      height: control_h
    )
    |> Button.draw(
      id: :edit_todo,
      label: "Edit",
      at: {pad + 120, y},
      width: 90,
      height: control_h
    )
    |> Button.draw(
      id: :delete_todo,
      label: "Delete",
      at: {pad + 220, y},
      width: 90,
      height: control_h,
      variant: :danger
    )
  end

  # The close control sits where every window puts it: a square X in the
  # top-right corner, clear of the title.
  defp close_button(graph, frame) do
    size = Theme.height(:control)

    Button.draw(graph,
      id: :close_details,
      label: "×",
      at: {frame.size.width - size - Theme.space(:md), Theme.space(:md)},
      width: size,
      height: size,
      font_size: Theme.font_size(:heading)
    )
  end

  # The editor's tag field: chips beside it, the band under it.
  defp editor_tag_geometry(%{frame: frame}) do
    %{
      chips_x: 178,
      width: frame.size.width - Theme.space(:lg) * 2,
      band_dy: 38,
      band_h: 84,
      max_rows: 3
    }
  end

  defp editor(%{frame: frame, draft: draft} = state, todo) do
    pad = Theme.space(:lg)
    width = frame.size.width - pad * 2
    control_h = Theme.height(:control)
    seed = state.field_seed || draft
    # The tag row and its label band sit under the description, which gives
    # up their height (QA B-068). Born at the session's first size, so a
    # resize leaves the params alone (`size_editor_fields/1`).
    born = state.editor_born || editor_sizes(frame)
    tags_y = editor_tags_y(frame)

    Graph.build()
    # Pressable, so a press on empty editor space can keep a field typing
    # (QA B-125).
    |> Scenic.Primitives.rect(frame.size.box,
      fill: Theme.color(:surface),
      id: :editor_panel,
      input: [:cursor_button]
    )
    |> Scenic.Primitives.text("Editing",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:accent),
      translate: {pad, 32}
    )
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: born.title_editor}),
        id: :title_editor,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        initial_text: seed.title,
        # Caret at the end, so typing adds to the title rather than
        # prefixing it (QA B-008). Columns are 1-based characters.
        initial_cursor: {1, String.length(seed.title) + 1},
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :title_editor,
      translate: {pad, 44}
    )
    # Named like the viewer's and the dialog's box: empty, it was a big
    # unnamed rectangle (QA B-456). It sits in the gap under the title.
    |> Scenic.Primitives.text("Description",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, 89}
    )
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: born.description_editor}),
        id: :description_editor,
        input_mode: :direct,
        hit_test_press: true,
        # Shift+Tab walks to Title (move_editor_focus/2); unindenting the
        # text it left as well gave one key two meanings (Merlinex M-613).
        shift_tab_unindents: false,
        initial_text: seed.description,
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :description_editor,
      translate: {pad, 96}
    )
    |> Scenic.Primitives.text("Tags",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, tags_y - 8}
    )
    |> NamedComponent.add(
      TextField,
      %{
        frame: Widgex.Frame.new(%{pin: {0, 0}, size: {170, control_h}}),
        id: :tag_editor,
        mode: :single_line,
        input_mode: :direct,
        hit_test_press: true,
        initial_text: "",
        font: Theme.font(Theme.font_size(:body)),
        colors: Theme.field_colors(:sunken)
      },
      id: :tag_editor,
      translate: {pad, tags_y}
    )
    |> TagEditor.draw_chips(draft.tags, editor_tag_geometry(state), {pad, tags_y})
    |> Scenic.Primitives.text("ctrl+s saves, esc cancels",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, frame.size.height - 58}
    )
    |> Button.draw(
      id: :cancel_edit,
      label: "Cancel",
      at: {frame.size.width - 200 - pad, frame.size.height - control_h - Theme.space(:md)},
      width: 90,
      height: control_h
    )
    |> Button.draw(
      id: :save_todo,
      label: "Save",
      at: {frame.size.width - 100 - pad, frame.size.height - control_h - Theme.space(:md)},
      width: 90,
      height: control_h,
      variant: :primary
    )
    # Over the hint and the buttons, as the dialog's is: in a short window
    # the description stops shrinking and the band reaches down to them, and
    # a press on a label drawn under Cancel pressed Cancel (QA B-142).
    |> TagEditor.draw_band(state, draft.tags, editor_tag_geometry(state), {pad, tags_y})
    |> link_choices_box(state, todo, pad, tags_y + editor_tag_geometry(state).band_dy, width)
    |> pickers(todo, false, frame)
  end
end
