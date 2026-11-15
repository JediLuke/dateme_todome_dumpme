defmodule TodoMe.Core.Tree do
  @moduledoc """
  The list as a tree of subtasks (QA INBOX U-010, B-165 piece 1).

  `rows/3` turns the whole collection, the query's matches (already sorted)
  and the set of expanded uuids into the rows the list draws, top to bottom.
  Each row is

      %{uuid, depth, caret, context?, hidden, loop?, wait_loop?, more_levels}

  - `depth`: 0 for a top-level row, one more per level of nesting.
  - `caret`: `:none` when the row has no children to draw, else `:expanded`
    or `:collapsed`. A row's children are drawn only when it is `:expanded`.
  - `context?`: the row doesn't match the query and is drawn only because
    something below it does (the user's "Under a dimmed parent"). A context
    row is always expanded down to its matches.
  - `hidden`: how many of the row's children the query leaves out (the
    "2 subtasks hidden" note). Always 0 when nothing is filtered out.
  - `loop?`: a "↻ (loops back)" leaf. Its uuid is a TODO already drawn
    above it on the same branch; it has no caret and no children.
  - `wait_loop?`: under `:default`, this TODO is the one a stored loop of
    "blocked by" links among its siblings was broken at: its waits on the
    rest of the loop were ignored to order them (U-011's ↻, B-275).
  - `more_levels`: set on a row at the depth limit that still has children
    to draw. It gets no caret; this counts the levels below it.

  The rules, from U-010:

  - Top-level rows are the TODOs with no live parent (none, missing or
    deleted) and one member of each loop of parents, the oldest by
    `created`, so every TODO can be reached. They come in the query's
    order; a context row takes the place of its first match.
  - Children are drawn under their parent in the list's sort (`sort:`, the
    `Sort.apply/2` sort the matches came in), each level on its own, with
    creation order breaking a tie; `:default` is creation order (Q-041).
  - Under `:default`, siblings at every level are also blockers first
    (U-011, B-275 piece 5): `Blockers.sibling_order/1` puts each after the
    siblings it waits on, the order above breaking a tie. Only links
    between siblings count; at the top level, between the matched rows.
  - A branch is drawn once: a child already on the path above it is a
    `loop?` leaf instead, so stored data with a cycle can't repeat or hang.
  - At most 10 levels are drawn (`depth` 0..9).

  With `open_matches: true` (the search box has text, Q-036), every row is
  opened down to the matches below it, its other children counted in
  `hidden`; a row in `expanded` (the store passes the carets pressed open
  during this search) draws all its children instead, the misses dimmed as
  context; and a row whose children all miss still has a caret.
  """

  alias TodoMe.Core.{Blockers, Sort, Subtasks}

  @max_levels 10

  @doc "The number of levels drawn before a row shows `more_levels`."
  def max_levels, do: @max_levels

  @doc """
  The rows to draw for `matches` (the query's result, in its sort order),
  given the whole collection `all` and the `expanded` set of uuids.
  `opts`: `open_matches: true` while searching (see the moduledoc), and
  `sort:` for the order of each row's children (default `:default`).
  """
  def rows(all, matches, expanded, opts \\ []) do
    live = all |> Enum.reject(&Map.get(&1, :deleted?, false)) |> Sort.canonical()
    by_uuid = Map.new(live, &{&1.uuid, &1})
    parent = Map.new(live, &{&1.uuid, live_parent(&1, by_uuid)})
    {kids, kid_loops} = children_by_parent(live, parent, Keyword.get(opts, :sort, :default))
    root = roots(live, parent)

    matched = for t <- matches, Map.has_key?(by_uuid, t.uuid), into: MapSet.new(), do: t.uuid
    shown = shown_set(matched, parent, root)

    {order, top_loops} =
      matches
      |> Enum.map(& &1.uuid)
      |> Enum.filter(&MapSet.member?(matched, &1))
      |> blockers_first(Keyword.get(opts, :sort, :default), live, by_uuid, root)

    ctx = %{
      kids: kids,
      matched: matched,
      shown: shown,
      expanded: MapSet.new(expanded),
      open_matches?: Keyword.get(opts, :open_matches, false),
      wait_loops: MapSet.union(kid_loops, top_loops)
    }

    order
    |> top_order(root)
    |> Enum.flat_map(&branch(&1, 0, [&1], ctx))
  end

  # The parent a TODO is drawn under: its `subtask_of` target while that is
  # live. A missing or deleted parent makes the TODO top-level.
  defp live_parent(tidbit, by_uuid) do
    case Subtasks.parent_uuid(tidbit) do
      nil -> nil
      uuid -> if Map.has_key?(by_uuid, uuid), do: uuid
    end
  end

  # `live` is in creation order, so each list of children is too, and the
  # sort, being stable, keeps that order among its ties. Also returns the
  # uuids a loop of waits was broken at, at every level.
  defp children_by_parent(live, parent, sort) do
    live
    |> Enum.group_by(&Map.fetch!(parent, &1.uuid))
    |> Map.delete(nil)
    |> Enum.map_reduce(MapSet.new(), fn {p, kids}, loops ->
      {ordered, looped} = order_siblings(kids, sort)
      {{p, Enum.map(ordered, & &1.uuid)}, MapSet.union(loops, looped)}
    end)
    |> then(fn {kids, loops} -> {Map.new(kids), loops} end)
  end

  defp order_siblings(kids, :default), do: Blockers.sibling_order(kids)
  defp order_siblings(kids, sort), do: {Sort.apply(kids, sort), MapSet.new()}

  # Under Default the matched top-level rows trade places so each comes after
  # the ones it waits on, the query's order breaking a tie (a filter such as
  # Top priority has its own). A wait through a top-level row the query hid
  # still counts (B-322). A subtask's match keeps its slot, so a context row
  # still takes the place of its first match.
  defp blockers_first(order, :default, live, by_uuid, root) do
    top? = &(Map.fetch!(root, &1) == &1)
    group = Enum.filter(live, &top?.(&1.uuid))

    {tops, looped} =
      order
      |> Enum.filter(top?)
      |> Enum.map(&Map.fetch!(by_uuid, &1))
      |> Blockers.sibling_order(group)

    order
    |> Enum.map_reduce(Enum.map(tops, & &1.uuid), fn uuid, tops ->
      if top?.(uuid), do: {hd(tops), tl(tops)}, else: {uuid, tops}
    end)
    |> elem(0)
    |> then(&{&1, looped})
  end

  defp blockers_first(order, _sort, _live, _by_uuid, _root), do: {order, MapSet.new()}

  # Every TODO's top-level row: the end of its chain of parents, or, when the
  # chain runs into a loop, the loop's oldest member. Walked once per TODO;
  # the collection bounds each walk, so a loop can't hang it.
  defp roots(live, parent) do
    rank = live |> Enum.with_index() |> Map.new(fn {t, i} -> {t.uuid, i} end)
    Map.new(live, &{&1.uuid, root_of(&1.uuid, parent, rank)})
  end

  defp root_of(uuid, parent, rank), do: climb(uuid, parent, rank, [uuid], MapSet.new([uuid]))

  defp climb(uuid, parent, rank, path, seen) do
    case Map.fetch!(parent, uuid) do
      nil ->
        uuid

      next ->
        if MapSet.member?(seen, next) do
          # `path` is newest first; the loop is everything back to `next`.
          path
          |> Enum.take_while(&(&1 != next))
          |> then(&[next | &1])
          |> Enum.min_by(&Map.fetch!(rank, &1))
        else
          climb(next, parent, rank, [next | path], MapSet.put(seen, next))
        end
    end
  end

  # What a query draws: its matches and every ancestor between a match and
  # its top-level row. Nothing filtered out means everything is drawn.
  defp shown_set(matched, parent, root) do
    Enum.reduce(matched, matched, fn uuid, acc ->
      ancestors(uuid, parent, Map.fetch!(root, uuid), acc)
    end)
  end

  defp ancestors(uuid, _parent, uuid, acc), do: acc

  defp ancestors(uuid, parent, top, acc) do
    up = Map.fetch!(parent, uuid)
    ancestors(up, parent, top, MapSet.put(acc, up))
  end

  # A matching top-level row keeps its own place in the query's order; a
  # context row takes the place of its first match.
  defp top_order(order, root) do
    own = order |> Enum.with_index() |> Map.new()

    order
    |> Enum.with_index()
    |> Enum.reduce(%{}, fn {uuid, i}, acc -> Map.put_new(acc, Map.fetch!(root, uuid), i) end)
    |> Enum.sort_by(fn {top, first} -> Map.get(own, top, first) end)
    |> Enum.map(&elem(&1, 0))
  end

  defp branch(uuid, depth, path, ctx) do
    {drawn, hidden} = split_kids(uuid, ctx)
    context? = not MapSet.member?(ctx.matched, uuid)

    row = %{
      uuid: uuid,
      depth: depth,
      caret: :none,
      context?: context?,
      hidden: length(hidden),
      loop?: false,
      wait_loop?: MapSet.member?(ctx.wait_loops, uuid),
      more_levels: 0
    }

    cond do
      drawn == [] and hidden != [] and ctx.open_matches? ->
        [%{row | caret: :collapsed}]

      drawn == [] ->
        [row]

      depth + 1 >= @max_levels ->
        [%{row | more_levels: height(uuid, [uuid], ctx)}]

      context? or ctx.open_matches? or MapSet.member?(ctx.expanded, uuid) ->
        [%{row | caret: :expanded} | Enum.flat_map(drawn, &child(&1, depth + 1, path, ctx))]

      true ->
        [%{row | caret: :collapsed}]
    end
  end

  # The children a row draws when open, and the ones it leaves out. While
  # searching, a row the user opened draws them all (Q-036).
  defp split_kids(uuid, ctx) do
    all_kids = Map.get(ctx.kids, uuid, [])

    if ctx.open_matches? and MapSet.member?(ctx.expanded, uuid),
      do: {all_kids, []},
      else: Enum.split_with(all_kids, &MapSet.member?(ctx.shown, &1))
  end

  defp child(uuid, depth, path, ctx) do
    if uuid in path,
      do: [loop_row(uuid, depth)],
      else: branch(uuid, depth, [uuid | path], ctx)
  end

  defp loop_row(uuid, depth) do
    %{
      uuid: uuid,
      depth: depth,
      caret: :none,
      context?: false,
      hidden: 0,
      loop?: true,
      wait_loop?: false,
      more_levels: 0
    }
  end

  # The levels below `uuid` that would be drawn, a loop's closing leaf
  # counting as one.
  defp height(uuid, path, ctx) do
    uuid
    |> split_kids(ctx)
    |> elem(0)
    |> Enum.map(fn kid -> if kid in path, do: 1, else: 1 + height(kid, [kid | path], ctx) end)
    |> Enum.max(fn -> 0 end)
  end
end
