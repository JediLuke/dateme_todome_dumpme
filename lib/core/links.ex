defmodule TodoMe.Core.Links do
  @moduledoc """
  Hyperlinks in a description (QA B-075, INBOX U-007): reading and writing
  the memex's link form, `[Title](memex://<uuid>)`. The uuid is the target,
  so a link survives the target being renamed; the stored title is only a
  fallback for a target that is gone.

  The pattern is memelex's own (`Memelex.Utils.LinkParser`): a 36-character
  lowercase hex uuid, and display text with no `]`. It has to stay the same,
  so that what the pane draws as a link is exactly what memelex keeps a
  `mentions` link for.
  """

  alias TodoMe.Core.Similar

  @link ~r/\[([^\]]*)\]\(memex:\/\/([a-f0-9\-]{36})\)/

  @doc """
  The description as `{:text, string}` and `{:link, %{text:, uuid:}}`
  segments, in order, with no empty text between or around links. Joining
  the text segments and `link/2` of each link gives the description back.
  """
  def segments(text) when is_binary(text) do
    {segments, rest_at} =
      @link
      |> Regex.scan(text, return: :index)
      |> Enum.reduce({[], 0}, fn [{at, length}, display, uuid], {acc, from} ->
        # memelex's match runs from the first unclosed `[`, so text typed
        # before the link's own `[` lands in the display text; the viewer
        # draws the target's title there, and hid it (QA B-339). The link
        # starts at the display text's last `[`; what precedes it is text.
        {own, display} = own_bracket(text, at, display)
        link = {:link, %{text: slice(text, display), uuid: slice(text, uuid)}}
        {[link | plain(acc, text, from, own)], at + length}
      end)

    segments
    |> plain(text, rest_at, byte_size(text))
    |> Enum.reverse()
  end

  def segments(_text), do: []

  @doc """
  The description as it reads, with each link replaced by
  `title_of.(uuid, stored_text)` and the `(memex://…)` markup gone.
  """
  def display_text(text, title_of) when is_binary(text) and is_function(title_of, 2) do
    Enum.map_join(segments(text), fn
      {:text, plain} -> plain
      {:link, %{text: stored, uuid: uuid}} -> title_of.(uuid, stored)
    end)
  end

  def display_text(_text, _title_of), do: ""

  @doc "Each link target's uuid once, in the order they first appear."
  def uuids(text) do
    for({:link, %{uuid: uuid}} <- segments(text), do: uuid) |> Enum.uniq()
  end

  @doc """
  A link to `uuid` showing `title`, in the memex's form. Square brackets in
  the title become round ones, since a `]` would end the display text early;
  an empty title shows as "Untitled", so the link still has something to
  click.
  """
  def link(title, uuid) when is_binary(uuid) do
    display =
      case String.trim(title || "") do
        "" -> "Untitled"
        _text -> title |> String.replace("[", "(") |> String.replace("]", ")")
      end

    "[#{display}](memex://#{uuid})"
  end

  @doc """
  The `[[` the caret is in, for the description editor's link picker (QA
  B-075 piece 3): `%{query:, from:, to:}` when the caret's line has a `[[`
  before the caret and no bracket between them; nil otherwise. Positions are
  the TextField's `{line, column}`, 1-based and counted in graphemes: `from`
  is the first `[`, `to` is the caret.

  Nil too when the caret is in a link's display text (B-199), i.e. what
  follows it reaches a link's `](memex://<uuid>)` with no `[` on the way: a
  pick there would nest a link in that one and break it.

  A caret past its line's end reads as the end: the TextField counts a
  column for each codepoint typed, even one that joins the grapheme before
  it (a skin tone, a ZWJ), so after "👍🏽" its caret runs past the line
  (QA B-267).
  """
  def open_query(text, {line, col}) when is_binary(text) and line >= 1 and col >= 1 do
    rows = String.split(text, "\n")
    row = Enum.at(rows, line - 1)
    col = if row, do: min(col, String.length(row) + 1), else: col

    if row && !in_link_text?(rows, line, col) do
      before = String.slice(row, 0, col - 1)

      # Overlapping, so the last `[[` of "[[[" is the one the query follows.
      case Regex.scan(~r/\[(?=\[)/, before, return: :index) |> List.last() do
        [{at, 1}] ->
          query = binary_part(before, at + 2, byte_size(before) - at - 2)
          from = {line, String.length(binary_part(before, 0, at)) + 1}

          if String.contains?(query, ["[", "]"]),
            do: nil,
            else: %{query: query, from: from, to: {line, col}}

        nil ->
          nil
      end
    end
  end

  def open_query(_text, _caret), do: nil

  defp in_link_text?(rows, line, col) do
    after_caret =
      [String.slice(Enum.at(rows, line - 1), (col - 1)..-1//1) | Enum.drop(rows, line)]
      |> Enum.join("\n")

    Regex.match?(~r/\A[^\[\]]*\]\(memex:\/\/[a-f0-9\-]{36}\)/, after_caret)
  end

  @doc """
  Up to `:limit` (default 5) TODOs a description could link to for `query`,
  matched by title as the New TODO dialog's duplicate list matches
  (`Core.Similar`): never the TODO being edited (`uuid`) or a deleted one;
  open ones first among equally close matches (QA B-262).
  """
  def candidates(all, uuid, query, opts \\ []) do
    pool = Enum.reject(all, &(&1.uuid == uuid or Map.get(&1, :deleted?, false)))

    query
    |> Similar.picker_titles(pool, limit: length(pool), open_first: true)
    |> Enum.take(Keyword.get(opts, :limit, 5))
  end

  @doc """
  The TODOs in `all` whose descriptions link to `todo` (QA B-075 piece 4,
  "Linked from"): its `mentions` backlinks that are live TODOs, each once,
  in backlink order. A backlink from a memex note, a subtask link or a
  deleted TODO is left out.
  """
  def linked_from(all, %{uuid: uuid} = todo) do
    by_uuid = Map.new(all, &{&1.uuid, &1})

    for(
      %{kind: "mentions", uuid: from} <- Map.get(todo, :backlinks) || [],
      from != uuid,
      do: from
    )
    |> Enum.uniq()
    |> Enum.map(&Map.get(by_uuid, &1))
    |> Enum.reject(&(is_nil(&1) or Map.get(&1, :deleted?, false)))
  end

  def linked_from(_all, _todo), do: []

  @doc """
  `text` with the `[[query` that `open_query/2` found replaced by a link to
  `uuid` showing `title`, and the caret just after the link.
  """
  def complete(text, %{from: {line, from}, to: {line, to}}, title, uuid) do
    link = link(title, uuid)
    rows = String.split(text, "\n")
    row = Enum.at(rows, line - 1)
    row = String.slice(row, 0, from - 1) <> link <> String.slice(row, (to - 1)..-1//1)

    {rows |> List.replace_at(line - 1, row) |> Enum.join("\n"),
     {line, from + String.length(link)}}
  end

  defp plain(acc, _text, from, to) when to <= from, do: acc
  defp plain(acc, text, from, to), do: [{:text, binary_part(text, from, to - from)} | acc]

  defp slice(text, {at, length}), do: binary_part(text, at, length)

  # The byte where the link's own `[` is, and its display text after it.
  defp own_bracket(text, at, {d_at, d_len} = display) do
    case :binary.matches(slice(text, display), "[") do
      [] ->
        {at, display}

      matches ->
        {last, 1} = List.last(matches)
        {d_at + last, {d_at + last + 1, d_len - last - 1}}
    end
  end
end
