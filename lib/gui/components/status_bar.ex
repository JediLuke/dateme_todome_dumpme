defmodule TodoMe.GUI.Components.StatusBar do
  @moduledoc """
  The bottom line: how many TODOs are showing and how many are open, late and
  due today (T-98); on the right the date in words and the zone when it is
  not the system clock (T-98), and left of it any transient message or
  write error. It draws no key hints: help says the keys (shell spec §2).

  It exists mostly so that two things stop being invisible. `last_error` was
  published by the store and rendered nowhere, so a failed write looked
  exactly like a successful one (`DEEP_DIVE.md` D17).

  Counts and messages are cheap text, so this component re-renders its own graph
  on a snapshot rather than modifying primitives — it owns no input widget and
  no focus, which is precisely why it is allowed to.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias TodoMe.Core.{Clock, Query}
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  # The error's × target and the gap between it and the error's text
  # (shell spec §2: "a 20 × 20 × that dismisses it"; mockup 8 px gap).
  @dismiss_size Theme.height(:dismiss)
  @dismiss_gap Theme.space(:sm)
  @dismiss_room @dismiss_size + @dismiss_gap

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

  # The error's × (shell spec §2): the error stays until the next good
  # write, and this is how a person who has read it puts it away (T-98).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :dismiss_error, scene) do
    TodoStore.dismiss_error()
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
    |> message_or_nothing(todos, view, frame, baseline)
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

  # What the count label shares with a gap and the message once the
  # date, the counts and the gaps have their room (shell spec §2 "When the
  # bar is full"): `W − 2·pad − date_w − gap − counts_w`, `counts_w` holding
  # the gap before the counts. The date and the counts are never cut.
  defp shared_room(%{all: all} = todos, frame) do
    counts_w = items_width(open_counts(all)) + Theme.space(:status_gap)

    frame.size.width - 2 * Theme.space(:md) - date_width(todos) - Theme.space(:status_gap) -
      counts_w
  end

  # The message or error the bar shows, before any cut; nil for none.
  defp message_text(%{last_error: error} = todos, view) when is_binary(error) do
    if newer_than_error?(view, todos),
      do: message_text(%{todos | last_error: nil}, view),
      else: "! " <> error
  end

  defp message_text(_todos, %{status_message: %{text: text}}), do: text
  defp message_text(_todos, _view), do: nil

  # A write error outranks a transient message: the least dismissable thing
  # wins the line. A message newer than the error
  # shows until it clears, then the error, still true, comes back: a refused
  # click under an old refusal looked dead (QA B-294).
  defp message_or_nothing(graph, %{last_error: error} = todos, view, frame, baseline)
       when is_binary(error) do
    if newer_than_error?(view, todos),
      do: message_or_nothing(graph, %{todos | last_error: nil}, view, frame, baseline),
      else:
        graph
        |> dismiss_button(frame, todos)
        |> centred(
          fit("! " <> error, frame, todos, view, @dismiss_room),
          Theme.color(:overdue),
          frame,
          todos,
          baseline,
          @dismiss_room
        )
  end

  defp message_or_nothing(
         graph,
         todos,
         %{status_message: %{text: text}} = view,
         frame,
         baseline
       ) do
    centred(
      graph,
      fit(text, frame, todos, view),
      Theme.color(:text),
      frame,
      todos,
      baseline
    )
  end

  # No message, nothing: the key hints went (shell spec §2; T-98). Help says
  # the keys, and the line between the counts and the date stays bare.
  defp message_or_nothing(graph, _todos, _view, _frame, _baseline), do: graph

  defp newer_than_error?(%{status_message: %{at: at}}, %{last_error_at: error_at})
       when is_integer(at) and is_integer(error_at),
       do: at > error_at

  defp newer_than_error?(_view, _todos), do: false

  defp centred(graph, text, fill, frame, todos, baseline, room \\ 0) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: fill,
      text_align: :right,
      translate: {right_of_message(frame, todos) - room, baseline}
    )
  end

  # The error's × (shell spec §2, mockup `?state=error`): a 20 × 20 target
  # right of the error and left of the date. The circle carries the id and
  # the input (a group is never hit-tested); at rest it is the bar's own
  # fill, so only the × shows.
  defp dismiss_button(graph, frame, todos) do
    r = @dismiss_size / 2
    cx = right_of_message(frame, todos) - r
    cy = frame.size.height / 2

    graph
    |> Scenic.Primitives.circle(r,
      id: :dismiss_error,
      fill: Theme.color(:bar),
      input: [:cursor_button],
      translate: {cx, cy}
    )
    |> Scenic.Primitives.text("×",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_faint),
      text_align: :center,
      translate: {cx, frame.size.height / 2 + 4}
    )
  end

  defp right_of_message(frame, todos),
    do: frame.size.width - Theme.space(:md) - date_width(todos) - Theme.space(:status_gap)

  # The text left of the date gets what the left end and the date leave it,
  # shortened with "…" rather than run back over the count (QA B-104: a long
  # title's "Created" message overprinted it in an 800px window) or under the
  # date (shell spec §2).
  defp fit(text, frame, todos, view, reserved \\ 0) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    room =
      frame.size.width - Theme.space(:md) * 2 - left_width(todos, view, frame) -
        Theme.space(:status_gap) * 2 - date_width(todos) - reserved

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
      text
      |> titles()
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

  # The TODO titles a message quotes, found from the message's shape rather
  # than by pairing quote marks: a title may hold a `"` of its own (`12"
  # pipe`, `email "Bob"`), and pairing took its pieces for titles, cut them
  # to `"…"` and still lost the reason (QA F-044, T-159). Only `Moved "…"
  # under "…"` names two TODOs; every other message names one, from its
  # first quote to its last, its reason or count after it carrying none.
  defp titles(text) do
    case Regex.run(~r/^Moved "(.+)" under "(.+)"$/su, text, capture: :all_but_first) do
      [child, parent] ->
        [child, parent]

      nil ->
        case Regex.run(~r/^[^"]*"(.+)"[^"]*$/su, text, capture: :all_but_first) do
          [title] -> [title]
          nil -> []
        end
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

    longest = text |> titles() |> Enum.max_by(&String.length/1, fn -> nil end)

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

  # The query's matches, not the drawn rows: a dimmed parent drawn for its
  # subtask is no match, and a subtask behind a caret still is (QA B-165).
  # The query is quoted as it reads, whole: at 960 the search field shows
  # only a long query's tail, so the bar is where it reads in full (T-162;
  # its old cap at half the bar, QA B-222, kept room for key hints that went
  # with T-98). The bar keeps a trailing space for the caret (old Q-052), the
  # quote does not (QA F-004). Only the room decides a cut, with "…" inside
  # the quotes: when the bar is full the query gives way before the message,
  # which is drawn nowhere else, and never below its first six characters,
  # `N matching "plumb…"`, unless those would cost the message its end and
  # `"…"` alone would save it; then `"…"` (shell spec §2 "When the bar is
  # full"; QA F-043, T-157, T-165, T-167). Public for its unit tests only.
  @doc false
  def count_label(%{match_count: count, all: all, search: search} = todos, view, frame) do
    query = String.trim(search)

    cond do
      query != "" ->
        prefix = "#{count} matching "
        natural = prefix <> "\"" <> query <> "\""
        floor = prefix <> "\"" <> floor_query(query) <> "\""
        dropped = prefix <> "\"…\""
        message = message_text(todos, view)
        # What the message has beside a label of the given width.
        beside = fn label_w -> shared_room(todos, frame) - label_w - message_reserve(message) end

        target =
          case message do
            nil -> shared_room(todos, frame)
            message -> beside.(Theme.space(:status_gap)) - width(message)
          end

        cond do
          width(natural) <= target -> natural
          width(floor) < target -> quoted(prefix, query, target)
          keeps_end?(message, beside.(width(floor) + Theme.space(:status_gap))) -> floor
          keeps_end?(message, beside.(width(dropped) + Theme.space(:status_gap))) -> dropped
          true -> floor
        end

      all == [] ->
        nil

      # The Board draws `all`, not the filtered list (`KanbanPane`), so it
      # counts what it draws (Merlinex M-473, F-379).
      match?(%{mode: :kanban}, view) and length(all) == 1 ->
        "1 TODO"

      match?(%{mode: :kanban}, view) ->
        "#{length(all)} TODOs"

      true ->
        "#{count} of #{length(all)} TODOs"
    end
  end

  defp message_reserve("! " <> _error), do: @dismiss_room
  defp message_reserve(_message), do: 0

  # Whether a message keeps its end whole in `room` once its titles are at
  # their own floor: `"…"` for one with a reason, 16 characters for one
  # without (B-298). When the query's five characters would cost it that
  # end, the query drops in one step to `"…"`: the message's reason is its
  # only news, and a sliver of query (`"a v…"`) says nothing (shell spec §2
  # item 2, T-165's ruling). A query of six or fewer is not exempt, but the
  # drop must free the room the end lacks: when the end is lost beside `"…"`
  # too, or a one-character query is as wide as `"…"`, the floor stays and
  # the message is cut as `fit/4` cuts it (T-167).
  defp keeps_end?(nil, _room), do: true
  defp keeps_end?(message, room), do: width(message_floor(message)) <= room

  defp message_floor(message) do
    Enum.reduce(titles(message), message, fn title, text ->
      short =
        cond do
          reason?(message) ->
            "…"

          String.length(title) > @title_floor ->
            close_gap(String.slice(title, 0, @title_floor) <> "…")

          true ->
            title
        end

      String.replace(text, ~s("#{title}"), ~s("#{short}"), global: false)
    end)
  end

  # What of the query the count label keeps at its floor (shell spec §2
  # item 2, T-165): the query whole up to six characters, else its first
  # five and "…". `"…"` alone left "1" with nothing to say what it counted,
  # and gave the message only three characters more.
  @query_floor 6
  defp floor_query(query) do
    if String.length(query) <= @query_floor,
      do: query,
      else: close_gap(String.slice(query, 0, @query_floor - 1) <> "…")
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
end
