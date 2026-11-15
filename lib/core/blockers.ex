defmodule TodoMe.Core.Blockers do
  @moduledoc """
  The pure half of "blocked by" links (QA INBOX U-011, B-275 piece 1).

  A waiting TODO carries one typed link per blocker, `%{uuid: <blocker>,
  kind: "blocked_by"}`, the same shape as `subtask_of` (`Core.Subtasks`).
  A TODO can wait on any other TODO, not only a sibling.

  A TODO is *waiting* while at least one of its blockers is open: present,
  not deleted, and neither done nor cancelled. Nothing here changes a
  status; waiting is derived, and the status stays the user's own. A link
  to the TODO itself is ignored everywhere (the picker refuses one, but
  stored data may still carry it).

  `sibling_order/1` is the Default sort's order for one group of siblings:
  blockers first, the order given (creation order) breaking ties.
  """

  @kind "blocked_by"

  @doc "The link kind on the waiting TODO."
  def kind, do: @kind

  @doc """
  The uuids a TODO waits on: its `blocked_by` links, oldest (`created`)
  first, each uuid once, never its own.
  """
  def blocker_uuids(%{links: links, uuid: uuid}) do
    (links || [])
    |> Enum.filter(&(is_map(&1) and to_string(Map.get(&1, :kind)) == @kind))
    |> Enum.sort_by(&{is_nil(&1[:created]), to_string(&1[:created])})
    |> Enum.map(& &1[:uuid])
    |> Enum.filter(&(is_binary(&1) and &1 != uuid))
    |> Enum.uniq()
  end

  @doc """
  Each blocker as `{uuid, tidbit}`, or `{uuid, :gone}` when it is deleted or
  not in `all`, in `blocker_uuids/1`'s order (the pane's "Blocked by" list).
  """
  def blockers(all, tidbit) do
    by_uuid = Map.new(all, &{&1.uuid, &1})

    for uuid <- blocker_uuids(tidbit) do
      case Map.get(by_uuid, uuid) do
        nil -> {uuid, :gone}
        blocker -> if deleted?(blocker), do: {uuid, :gone}, else: {uuid, blocker}
      end
    end
  end

  @doc "The blockers that still count: present, not deleted, not done or cancelled."
  def open_blockers(all, tidbit) do
    for {_uuid, blocker} <- blockers(all, tidbit), blocker != :gone, open?(blocker), do: blocker
  end

  @doc "Whether `tidbit` waits on at least one open blocker. Its own status doesn't matter."
  def waiting?(all, tidbit), do: open_blockers(all, tidbit) != []

  @doc """
  `%{uuid => n}` for every live TODO waiting on `n > 0` open blockers, from
  one pass over `all` (the badge's "⛓ waiting on n", the board, `is:waiting`).
  """
  def waiting_counts(all) do
    open = for t <- all, not deleted?(t), open?(t), into: MapSet.new(), do: t.uuid

    all
    |> Enum.reject(&deleted?/1)
    |> Enum.map(&{&1.uuid, Enum.count(blocker_uuids(&1), fn u -> MapSet.member?(open, u) end)})
    |> Enum.filter(fn {_uuid, n} -> n > 0 end)
    |> Map.new()
  end

  @doc "The live TODOs that name `uuid` as a blocker, in the order given (the pane's \"Blocks\")."
  def blocks(all, uuid) when is_binary(uuid) do
    Enum.filter(all, &(not deleted?(&1) and uuid in blocker_uuids(&1)))
  end

  @doc """
  The TODOs `uuid` could be made to wait on, with titles like `draft`, for
  the pane's "⛓ blocked by…" picker (B-275 piece 3b). The matching is
  `Core.Similar`'s picker matching, so under three characters matches
  nothing.

  Never the TODO itself, a blocker it already has, or a deleted TODO. One
  that would close a loop stays listed: U-011's picker refuses it and says
  why, through the store's own check. Open TODOs come first, then done and
  cancelled ones, each closest first; at most `:limit` (default 4, the
  rows "make subtask of…" draws).
  """
  def blocker_candidates(all, uuid, draft, opts \\ []) do
    shut =
      case Enum.find(all, &(&1.uuid == uuid)) do
        nil -> MapSet.new([uuid])
        current -> MapSet.new([uuid | blocker_uuids(current)])
      end

    candidates = Enum.reject(all, &(MapSet.member?(shut, &1.uuid) or deleted?(&1)))

    draft
    |> TodoMe.Core.Similar.picker_titles(candidates, limit: length(candidates), open_first: true)
    |> Enum.take(Keyword.get(opts, :limit, 4))
  end

  @doc """
  Whether making `waiting_uuid` wait on `blocker_uuid` would close a loop:
  the blocker is the TODO itself, or already waits on it, at any distance.

  A status doesn't break a loop (a done TODO can be reopened), but a deleted
  TODO's links don't count, as a deleted blocker doesn't. Each TODO is
  visited once, so a loop already in stored data ends the walk.
  """
  def would_loop?(all, waiting_uuid, blocker_uuid) do
    live = for t <- all, not deleted?(t), into: %{}, do: {t.uuid, t}
    waiting_uuid == blocker_uuid or reaches?(live, [blocker_uuid], waiting_uuid, MapSet.new())
  end

  defp reaches?(_live, [], _target, _seen), do: false

  defp reaches?(live, [uuid | rest], target, seen) do
    cond do
      uuid == target ->
        true

      MapSet.member?(seen, uuid) ->
        reaches?(live, rest, target, seen)

      true ->
        next = live |> Map.get(uuid) |> then(&if(&1, do: blocker_uuids(&1), else: []))
        reaches?(live, next ++ rest, target, MapSet.put(seen, uuid))
    end
  end

  @doc """
  One group of siblings in the Default sort's order (U-011): every TODO
  after the siblings it waits on, the order given breaking ties, so the
  first row is the oldest TODO that can be started.

  Returns `{ordered, looped}`. Only links between the siblings count, and a
  blocker's status doesn't: completing a TODO never moves a row. A loop in
  stored data (another memex client can write one) is broken at its oldest
  member, the earliest in the order given: its waits inside the loop are
  ignored, and its uuid is in `looped` for the ↻ marker.
  """
  def sibling_order([]), do: {[], MapSet.new()}

  def sibling_order(siblings) do
    {waits, looped} = loop_free_waits(siblings)
    by_index = siblings |> Enum.with_index() |> Map.new(fn {t, i} -> {i, t} end)

    ordered = waits |> kahn() |> Enum.map(&Map.fetch!(by_index, &1))
    {ordered, MapSet.new(looped, &Map.fetch!(by_index, &1).uuid)}
  end

  @doc """
  `sibling_order/1` for `matches`, the part of the sibling `group` (in
  creation order) that a search or filter left showing (QA B-322). A wait
  through a hidden sibling still orders two matches, and a loop is broken
  where the whole group breaks it, so the matches never trade places
  against the unfiltered order; `matches`' own order breaks the rest.
  """
  def sibling_order([], _group), do: {[], MapSet.new()}

  def sibling_order(matches, group) do
    {waits, looped} = loop_free_waits(group)
    at = group |> Enum.with_index() |> Map.new(fn {t, i} -> {t.uuid, i} end)
    shown = matches |> Enum.with_index() |> Map.new(fn {t, m} -> {Map.fetch!(at, t.uuid), m} end)

    # A match waits on each match it reaches, passing through hidden ones.
    match_waits =
      Map.new(shown, fn {i, m} ->
        {m, waits |> Map.fetch!(i) |> MapSet.to_list() |> reach_shown(waits, shown, MapSet.new())}
      end)

    by_match = matches |> Enum.with_index() |> Map.new(fn {t, m} -> {m, t} end)
    ordered = match_waits |> kahn() |> Enum.map(&Map.fetch!(by_match, &1))
    marked = for i <- looped, Map.has_key?(shown, i), do: by_match[shown[i]].uuid
    {ordered, MapSet.new(marked)}
  end

  defp reach_shown([], _waits, shown, seen),
    do: for(j <- seen, Map.has_key?(shown, j), into: MapSet.new(), do: shown[j])

  defp reach_shown([j | rest], waits, shown, seen) do
    cond do
      MapSet.member?(seen, j) -> reach_shown(rest, waits, shown, seen)
      Map.has_key?(shown, j) -> reach_shown(rest, waits, shown, MapSet.put(seen, j))
      true -> reach_shown(MapSet.to_list(waits[j]) ++ rest, waits, shown, MapSet.put(seen, j))
    end
  end

  # `waits[i]`, the set of sibling indexes i waits on, with every loop in
  # stored data broken (see `sibling_order/1`), and the indexes broken at.
  defp loop_free_waits(siblings) do
    index = siblings |> Enum.with_index() |> Map.new(fn {t, i} -> {t.uuid, i} end)

    # waits[i] is the set of sibling indexes i waits on.
    waits =
      for {t, i} <- Enum.with_index(siblings), into: %{} do
        on = t |> blocker_uuids() |> Enum.map(&Map.get(index, &1))
        {i, on |> Enum.reject(&(is_nil(&1) or &1 == i)) |> MapSet.new()}
      end

    # Only a sibling that waits and is waited on can be on a loop.
    waited_on = waits |> Map.values() |> Enum.reduce(MapSet.new(), &MapSet.union/2)
    suspects = waits |> Map.keys() |> Enum.filter(&MapSet.member?(waited_on, &1)) |> Enum.sort()
    break_loops(waits, suspects, [])
  end

  # Walk the siblings oldest first; one on a loop has its waits on the TODOs
  # it reaches (the rest of every loop through it) dropped, which takes it
  # off every loop. A later member of the same loop is then on none.
  defp break_loops(waits, [], looped), do: {waits, Enum.reverse(looped)}

  defp break_loops(waits, [i | rest], looped) do
    reach = reachable(waits, MapSet.to_list(Map.fetch!(waits, i)), MapSet.new())

    if MapSet.member?(reach, i) do
      inside = Enum.filter(Map.fetch!(waits, i), &(i in reachable(waits, [&1], MapSet.new())))
      waits = Map.update!(waits, i, &MapSet.difference(&1, MapSet.new(inside)))
      break_loops(waits, rest, [i | looped])
    else
      break_loops(waits, rest, looped)
    end
  end

  # The given indexes and every index they wait on, directly or not.
  defp reachable(_waits, [], seen), do: seen

  defp reachable(waits, [j | rest], seen) do
    if MapSet.member?(seen, j),
      do: reachable(waits, rest, seen),
      else: reachable(waits, MapSet.to_list(Map.fetch!(waits, j)) ++ rest, MapSet.put(seen, j))
  end

  # Kahn's algorithm, always taking the lowest ready index.
  defp kahn(waits) do
    pending = Map.new(waits, fn {i, on} -> {i, MapSet.size(on)} end)

    unblocks =
      Enum.reduce(waits, %{}, fn {i, on}, acc ->
        Enum.reduce(on, acc, &Map.update(&2, &1, [i], fn list -> [i | list] end))
      end)

    ready = :gb_sets.from_list(for {i, 0} <- pending, do: i)
    take(ready, pending, unblocks, [])
  end

  defp take(ready, pending, unblocks, out) do
    if :gb_sets.is_empty(ready) do
      Enum.reverse(out)
    else
      {i, ready} = :gb_sets.take_smallest(ready)

      {ready, pending} =
        Enum.reduce(Map.get(unblocks, i, []), {ready, pending}, fn j, {ready, pending} ->
          left = Map.fetch!(pending, j) - 1
          ready = if left == 0, do: :gb_sets.add(j, ready), else: ready
          {ready, Map.put(pending, j, left)}
        end)

      take(ready, pending, unblocks, [i | out])
    end
  end

  defp open?(tidbit), do: tidbit.status not in ["done", "cancelled"]
  defp deleted?(tidbit), do: Map.get(tidbit, :deleted?, false)
end
