defmodule TodoMe.GUI.Components.StatusBar do
  @moduledoc """
  The bottom line: how many TODOs are showing and how many are open, late and
  due today (T-98); on the right the date in words and the zone when it is
  not the system clock (T-98), and left of it the key hints or any transient
  message.

  It exists mostly so that two things stop being invisible. `last_error` was
  published by the store and rendered nowhere, so a failed write looked
  exactly like a successful one (`DEEP_DIVE.md` D17). And a keyboard-driven
  app that never says which keys exist is only usable by whoever wrote it.

  Counts and hints are cheap text, so this component re-renders its own graph
  on a snapshot rather than modifying primitives — it owns no input widget and
  no focus, which is precisely why it is allowed to.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias TodoMe.Core.{Clock, Query}
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "StatusBar needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      frame: frame,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial(),
      view: Scenic.PubSub.get(Sources.view()) || %{mode: :list, focus: :list, status_message: nil}
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    rerender(scene, %{scene.assigns.state | todos: todos})
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    rerender(scene, %{scene.assigns.state | view: view})
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size,
      do: {:noreply, assign(scene, state: state)},
      else: rerender(scene, state)
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  # A press here opens nothing, but blurred the field being typed in, and
  # nothing else heard it to give the keyboard back (QA B-185).
  @impl Scenic.Scene
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :status_background, scene) do
    ViewStore.keep_typing()
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # Coordinates here are local to the component: the renderizer translates it
  # to its frame's pin, so this graph starts at {0, 0}.
  defp render(%{frame: frame, todos: todos, view: view}) do
    pad = Theme.space(:md)
    baseline = frame.size.height / 2 + 4

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box,
      id: :status_background,
      fill: Theme.color(:bar),
      input: [:cursor_button]
    )
    |> Scenic.Primitives.line({{0, 0}, {frame.size.width, 0}}, stroke: {1, Theme.color(:border)})
    |> draw_left(left_items(todos, view, frame), pad, baseline)
    |> draw_date(todos, frame, baseline)
    |> message_or_hints(todos, view, frame, baseline)
  end

  # The right end: today in words, then the zone when it is not the system
  # clock, so a picked zone shows where it lands (shell spec §2, §7 item 4).
  # `today` is the store's, which turns at midnight (its day check), so the
  # bar does too.
  defp draw_date(graph, todos, frame, baseline) do
    Scenic.Primitives.text(graph, date_text(todos),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :right,
      translate: {frame.size.width - Theme.space(:md), baseline}
    )
  end

  defp date_text(todos) do
    today = Map.get(todos, :today) || Clock.today()
    in_words = Calendar.strftime(today, "%A %-d %B")

    case Map.get(todos, :time_zone, :system) do
      zone when is_binary(zone) -> in_words <> " · " <> Clock.label(zone)
      _system -> in_words
    end
  end

  defp date_width(todos) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(date_text(todos), size, metrics)
  end

  # The left end, `status_gap` apart: the view's count (until area 3's list
  # line takes it), then what is open in the whole collection (T-98): "n
  # open", "n late" in `overdue` and "n due today", the last two only when
  # there are any, or "nothing open", which is also all an empty memex says:
  # the list's body already reads "No TODOs yet" (shell spec §3).
  defp draw_left(graph, items, x, baseline) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    {graph, _x} =
      Enum.reduce(items, {graph, x}, fn {text, color}, {graph, x} ->
        graph =
          Scenic.Primitives.text(graph, text,
            font: Theme.font_name(),
            font_size: size,
            fill: Theme.color(color),
            translate: {x, baseline}
          )

        {graph, x + FontMetrics.width(text, size, metrics) + Theme.space(:status_gap)}
      end)

    graph
  end

  defp left_items(%{all: all} = todos, view, frame) do
    case count_label(todos, view, frame) do
      nil -> open_counts(all)
      label -> [{label, :text_muted} | open_counts(all)]
    end
  end

  defp open_counts(all) do
    case Query.counts(all) do
      %{open: 0} ->
        [{"nothing open", :text_muted}]

      %{open: open, late: late, due_today: due_today} ->
        [{"#{open} open", :text_muted}] ++
          if(late > 0, do: [{"#{late} late", :overdue}], else: []) ++
          if due_today > 0, do: [{"#{due_today} due today", :text_muted}], else: []
    end
  end

  defp left_width(todos, view, frame), do: items_width(left_items(todos, view, frame))

  defp items_width(items) do
    items
    |> Enum.map(fn {text, _color} -> width(text) end)
    |> Enum.sum()
    |> Kernel.+(Theme.space(:status_gap) * max(length(items) - 1, 0))
  end

  defp width(text) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  # What the count label shares with a gap and the message or hints once the
  # date, the counts and the gaps have their room (shell spec §2 "When the
  # bar is full"): `W − 2·pad − date_w − gap − counts_w`, `counts_w` holding
  # the gap before the counts. The date and the counts are never cut.
  defp shared_room(%{all: all} = todos, frame) do
    counts_w = items_width(open_counts(all)) + Theme.space(:status_gap)

    frame.size.width - 2 * Theme.space(:md) - date_width(todos) - Theme.space(:status_gap) -
      counts_w
  end

  # The message or error the bar shows, before any cut; nil for the hints.
  defp message_text(%{last_error: error} = todos, view) when is_binary(error) do
    if newer_than_error?(view, todos),
      do: message_text(%{todos | last_error: nil}, view),
      else: "! " <> error
  end

  defp message_text(_todos, %{status_message: %{text: text}}), do: text
  defp message_text(_todos, _view), do: nil

  # A write error outranks a transient message, which outranks the hints: the
  # least dismissable thing wins the line. A message newer than the error
  # shows until it clears, then the error, still true, comes back: a refused
  # click under an old refusal looked dead (QA B-294).
  defp message_or_hints(graph, %{last_error: error} = todos, view, frame, baseline)
       when is_binary(error) do
    if newer_than_error?(view, todos),
      do: message_or_hints(graph, %{todos | last_error: nil}, view, frame, baseline),
      else:
        centred(
          graph,
          fit("! " <> error, frame, todos, view),
          Theme.color(:error),
          frame,
          todos,
          baseline
        )
  end

  defp message_or_hints(
         graph,
         todos,
         %{status_message: %{text: text, severity: severity}} = view,
         frame,
         baseline
       ) do
    centred(
      graph,
      fit(text, frame, todos, view),
      severity_color(severity),
      frame,
      todos,
      baseline
    )
  end

  defp message_or_hints(graph, todos, view, frame, baseline) do
    Scenic.Primitives.text(graph, fit(space_hint(hints(view, todos), todos), frame, todos, view),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :right,
      translate: {right_of_message(frame, todos), baseline}
    )
  end

  defp newer_than_error?(%{status_message: %{at: at}}, %{last_error_at: error_at})
       when is_integer(at) and is_integer(error_at),
       do: at > error_at

  defp newer_than_error?(_view, _todos), do: false

  defp centred(graph, text, fill, frame, todos, baseline) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: fill,
      text_align: :right,
      translate: {right_of_message(frame, todos), baseline}
    )
  end

  defp right_of_message(frame, todos),
    do: frame.size.width - Theme.space(:md) - date_width(todos) - Theme.space(:status_gap)

  # The text left of the date gets what the left end and the date leave it,
  # shortened with "…" rather than run back over the count (QA B-104: a long
  # title's "Created" message overprinted it in an 800px window) or under the
  # date (shell spec §2).
  defp fit(text, frame, todos, view) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    room =
      frame.size.width - Theme.space(:md) * 2 - left_width(todos, view, frame) -
        Theme.space(:status_gap) * 2 - date_width(todos)

    # `shorten/5` keeps room for its "…" even when the text would fit whole,
    # so a line exactly as wide as its room lost its last letter (QA B-384).
    fits? = FontMetrics.width(text, size, metrics) <= room
    # Titles squeezed into the whole room first: a line they make fit needs
    # no end cut, so it keeps no room for a "…" it doesn't draw and sits
    # `status_gap` after the counts (shell spec §2 item 3; T-158).
    whole = if room > 0 and not fits?, do: squeeze_message(text, room, size, metrics)

    squeezed =
      if room > 0 and not fits?,
        do: squeeze_message(text, room - FontMetrics.width("…", size, metrics), size, metrics),
        else: text

    if is_binary(whole) and FontMetrics.width(whole, size, metrics) <= room do
      whole
    else
      case room > 0 and not fits? and
             FontMetrics.shorten(squeezed, room, size, metrics, terminator: "…") do
        false when fits? -> text
        ^text -> text
        shortened when is_binary(shortened) -> close_gap(shortened)
        _no_room -> ""
      end
    end
  end

  # A message that ends in a reason after its last quoted title (`Created
  # "…": hidden by the search`) keeps the reason, its only news: once its
  # titles are at their floor they go on down, longest first, to `"…"`
  # alone before the end is cut (shell spec §2 item 3, §7 item 6 "Reason
  # kept"; QA's plan feedback on T-157). `Moved "…" under "…"` has no reason
  # and keeps B-298's order: titles to 16, then the end.
  defp squeeze_message(text, room, size, metrics) do
    floored = squeeze_titles(text, room, size, metrics)

    if reason?(text),
      do: squeeze_titles_to_ellipsis(floored, room, size, metrics),
      else: floored
  end

  defp reason?(text) do
    case String.split(text, "\"") do
      [_no_quotes] -> false
      parts -> String.match?(List.last(parts), ~r/\p{L}/u)
    end
  end

  defp squeeze_titles_to_ellipsis(text, room, size, metrics) do
    excess = FontMetrics.width(text, size, metrics) - room

    longest =
      ~r/"([^"]+)"/u
      |> Regex.scan(text, capture: :all_but_first)
      |> List.flatten()
      |> Enum.reject(&(&1 == "…"))
      |> Enum.max_by(&String.length/1, fn -> nil end)

    if excess > 0 and is_binary(longest) do
      target = FontMetrics.width(longest, size, metrics) - excess
      short = shortest_cut(longest, target, size, metrics)

      text
      |> String.replace(~s("#{longest}"), ~s("#{short}"), global: false)
      |> squeeze_titles_to_ellipsis(room, size, metrics)
    else
      text
    end
  end

  # The longest start of `title` that, with its "…", is no wider than
  # `target`; `"…"` alone when none is.
  defp shortest_cut(title, target, size, metrics) do
    base = String.replace(title, ~r/…$/u, "")

    (String.length(base) - 1)..1//-1
    |> Enum.map(&close_gap(String.slice(base, 0, &1) <> "…"))
    |> Enum.find("…", &(FontMetrics.width(&1, size, metrics) <= target))
  end

  # A line too long for the room shortens its longest quoted title first,
  # down to a recognisable start, so `Moved "…" under "Plan the cobalt
  # expedition"` keeps naming both TODOs; cutting the end lost the parent
  # (QA B-298). Whatever still overflows is cut at the end, as before.
  @title_floor 16

  defp squeeze_titles(text, room, size, metrics) do
    excess = FontMetrics.width(text, size, metrics) - room

    longest =
      ~r/"([^"]+)"/u
      |> Regex.scan(text, capture: :all_but_first)
      |> List.flatten()
      |> Enum.max_by(&String.length/1, fn -> nil end)

    with true <- excess > 0 and is_binary(longest),
         true <- String.length(longest) > @title_floor,
         floor = FontMetrics.width(String.slice(longest, 0, @title_floor) <> "…", size, metrics),
         target = max(FontMetrics.width(longest, size, metrics) - excess, floor),
         short when is_binary(short) and short != longest <-
           FontMetrics.shorten(longest, target, size, metrics, terminator: "…") do
      text
      |> String.replace(~s("#{longest}"), ~s("#{close_gap(short)}"), global: false)
      |> squeeze_titles(room, size, metrics)
    else
      _fits_or_floor -> text
    end
  end

  # `FontMetrics.shorten/5` cuts at a character, so a cut just after a space
  # read "enter …", a gap before the "…" (QA B-255, as B-241).
  defp close_gap(shortened), do: String.replace(shortened, ~r/\s+…$/u, "…")

  defp severity_color(:error), do: Theme.color(:error)
  defp severity_color(:warning), do: Theme.color(:warning)
  defp severity_color(_info), do: Theme.color(:accent)

  # The query's matches, not the drawn rows: a dimmed parent drawn for its
  # subtask is no match, and a subtask behind a caret still is (QA B-165).
  # A long search is cut with "…" inside its quotes at half the bar, so the
  # hint keeps the other half (QA B-222). The query is quoted as it reads:
  # the bar keeps a trailing space for the caret (old Q-052), the quote does
  # not (QA F-004). When the bar is full the query gives way before the
  # message, which is drawn nowhere else, and never below `N matching "…"`
  # (shell spec §2 "When the bar is full"; QA F-043, T-157).
  defp count_label(%{match_count: count, all: all, search: search} = todos, view, frame) do
    query = String.trim(search)

    cond do
      query != "" ->
        prefix = "#{count} matching "
        natural = quoted(prefix, query, frame.size.width / 2 - Theme.space(:md))
        floor = prefix <> "\"…\""
        avail = shared_room(todos, frame)

        target =
          case message_text(todos, view) do
            nil -> avail
            message -> avail - Theme.space(:status_gap) - width(message)
          end

        cond do
          width(natural) <= target -> natural
          width(floor) >= target -> floor
          true -> quoted(prefix, query, target)
        end

      all == [] ->
        nil

      true ->
        "#{count} of #{length(all)} TODOs"
    end
  end

  defp quoted(prefix, text, width) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    room = width - FontMetrics.width(prefix <> "\"\"", size, metrics)
    # A query exactly as wide as its room kept whole (QA B-384), as in fit/3.
    fits? = FontMetrics.width(text, size, metrics) <= room

    case room > 0 and not fits? and
           FontMetrics.shorten(text, room, size, metrics, terminator: "…") do
      false when fits? -> prefix <> "\"" <> text <> "\""
      ^text -> prefix <> "\"" <> text <> "\""
      shortened when is_binary(shortened) -> prefix <> "\"" <> close_gap(shortened) <> "\""
      _no_room -> prefix <> "\"…\""
    end
  end

  # Over a pane whose TODO another client deleted, Enter, space and `<>` act
  # on nothing (QA B-422), so they are not offered, in the list (QA B-423)
  # or on the board (QA B-424).
  defp hints(%{dialog: nil, focus: :list, mode: mode, selected_uuid: uuid} = view, %{all: all})
       when mode in [:list, :kanban] and is_binary(uuid) do
    if Enum.any?(all, &(&1.uuid == uuid)), do: hints(view), else: vanished_hints(mode)
  end

  # With the pane shut, a cursor the list doesn't draw (a search hid the TODO
  # that was open) is on nothing you can see, so Enter and space act on
  # nothing either (QA B-425).
  defp hints(
         %{dialog: nil, focus: :list, mode: :list, selected_uuid: nil} = view,
         %{cursor: uuid, visible: visible}
       )
       when is_binary(uuid) do
    if Enum.any?(visible, &(&1.uuid == uuid)), do: hints(view), else: vanished_hints(:list)
  end

  defp hints(view, _todos), do: hints(view)

  # Enter presses the ringed button, whichever Tab left it on (QA Q-022). The
  # ring starts on Delete, or Just this one with subtasks (B-076 piece 3b).
  defp hints(%{dialog: :confirm_delete}), do: "tab choose    enter press    esc keep"
  defp hints(%{dialog: :confirm_complete}), do: "tab choose    enter press    esc cancel"
  defp hints(%{dialog: :new_todo}), do: "ctrl+enter create    esc cancel"
  defp hints(%{dialog: dialog}) when not is_nil(dialog), do: "esc cancel"
  # Tab is offered by the suggestion popup, the only thing that knows
  # whether Tab would complete anything (QA B-162). Enter and Esc hand the
  # keyboard back to whichever view is showing (QA B-280).
  defp hints(%{focus: :search, mode: :kanban}), do: "enter/esc back to board"
  defp hints(%{focus: :search, mode: :calendar}), do: "enter/esc back to calendar"
  defp hints(%{focus: :search}), do: "enter/esc back to list"
  # A field taking text keeps every letter (QA B-002), so offer only the keys
  # that still act there (QA B-009).
  defp hints(%{editing?: true}), do: "ctrl+s save    esc cancel"
  defp hints(%{focus: :subtask}), do: "enter add    esc back"
  # Enter takes the first TODO listed; Esc empties the field (QA B-196).
  defp hints(%{focus: :parent_pick}), do: "enter move under first    esc clear"
  defp hints(%{focus: :blocker_pick}), do: "enter blocked by first    esc clear"
  defp hints(%{focus: :details}), do: "e edit    esc close"

  defp hints(%{mode: :kanban}),
    do: "j/k move   h/l column   <> status   space done   enter open"

  # The calendar takes no list keys (QA B-296); a day or a TODO is a click.
  defp hints(%{mode: :calendar}), do: "c back to list   n new   / search"

  defp hints(_view), do: "j/k move   enter open   space done   n new   / search"

  # Space toggles: over a done TODO it reopens it (QA B-432).
  defp space_hint(hints, %{cursor: uuid, all: all}) when is_binary(uuid) do
    if Enum.any?(all, &(&1.uuid == uuid and &1.status == "done")),
      do: String.replace(hints, "space done", "space reopen"),
      else: hints
  end

  defp space_hint(hints, _todos), do: hints

  defp vanished_hints(:kanban), do: "j/k move   h/l column   n new   / search"
  defp vanished_hints(:list), do: "j/k move   n new   / search"
end
