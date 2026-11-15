defmodule TodoMe.Core.History do
  @moduledoc """
  Normalises a TidBit's history into entries the details timeline can render.

  Memelex has written history in more than one shape over the years and reads
  it back through a JSON round trip that atomises keys only when the atom
  already exists, so a single TODO's history can contain:

  * `%{timestamp: %DateTime{}, log: "..."}` — written in-process
  * `%{timestamp: "2026-08-16T…Z", log: "..."}` — after a reload
  * `%{"timestamp" => ..., "log" => ...}` — string keys, when the atoms were
    not loaded at decode time
  * a bare string — the oldest form
  * entries with neither key, from other memex features

  Nothing here raises: a timeline is decoration, and a malformed entry must
  not take out the pane that renders it. Anything unrecognisable becomes an
  entry with `text` and no `at`, which sorts last and still shows the user
  what is stored.
  """

  alias TodoMe.Core.{Clock, Dates}

  @type entry :: %{at: DateTime.t() | Date.t() | nil, text: String.t()}

  @doc """
  History entries, newest first.

  Undated entries keep their stored order and follow the dated ones, because
  their position in the list is the only ordering information they carry.
  """
  @spec entries(%Memelex.TidBit{}) :: [entry()]
  def entries(%Memelex.TidBit{history: history}) do
    history
    |> List.wrap()
    |> Enum.map(&normalise/1)
    |> Enum.reject(&(&1.text == ""))
    |> sort_newest_first()
  end

  @doc """
  The `count` most recent entries plus how many were left over.

  Returns `{entries, remaining}` so a pane can render "+ 7 earlier" rather
  than silently truncating — a list that hides its own length is the kind of
  half-truth `DEEP_DIVE` catalogues elsewhere in this family.
  """
  @spec recent(%Memelex.TidBit{}, pos_integer()) :: {[entry()], non_neg_integer()}
  def recent(%Memelex.TidBit{} = tidbit, count) when is_integer(count) and count > 0 do
    all = entries(tidbit)
    {Enum.take(all, count), max(length(all) - count, 0)}
  end

  @doc """
  A page of `count` entries starting `offset` entries back from the newest.

  Returns `{entries, offset, older}`: the page, the offset actually used,
  which is also how many newer entries sit above it, and how many older ones
  sit below. The offset is clamped so the oldest page is still full, as the
  details pane's subtask pager does (QA B-158).
  """
  @spec page(%Memelex.TidBit{}, integer(), pos_integer()) ::
          {[entry()], non_neg_integer(), non_neg_integer()}
  def page(%Memelex.TidBit{} = tidbit, offset, count)
      when is_integer(offset) and is_integer(count) and count > 0 do
    all = entries(tidbit)
    offset = offset |> min(length(all) - count) |> max(0)
    shown = all |> Enum.drop(offset) |> Enum.take(count)
    {shown, offset, length(all) - offset - length(shown)}
  end

  @doc """
  A short stamp for an entry: `YYYY-MM-DD HH:MM` in `zone` (the Settings
  zone) for a timestamp, so a session's edits can be told apart (QA Q-034);
  the day alone for an entry stamped with a bare day; `nil` with no date.
  """
  @spec stamp(entry(), :system | String.t()) :: String.t() | nil
  def stamp(entry, zone \\ Clock.time_zone())

  def stamp(%{at: nil}, _zone), do: nil

  def stamp(%{at: %DateTime{} = at}, zone),
    do: at |> Clock.local_datetime(zone) |> Calendar.strftime("%Y-%m-%d %H:%M")

  def stamp(%{at: at}, _zone) do
    case Dates.to_date(at) do
      %Date{} = date -> Date.to_iso8601(date)
      _unparseable -> nil
    end
  end

  defp normalise(entry) when is_map(entry) do
    %{at: Dates.parse(value(entry, :timestamp)), text: text_of(entry)}
  end

  defp normalise(entry) when is_binary(entry), do: %{at: nil, text: String.trim(entry)}
  defp normalise(entry), do: %{at: nil, text: inspect(entry)}

  defp text_of(entry) do
    case value(entry, :log) || value(entry, :message) || value(entry, :event) do
      text when is_binary(text) -> String.trim(text)
      nil -> describe(entry)
      other -> to_string_safe(other)
    end
  end

  # An entry with a timestamp but no log line still happened; show whatever it
  # carries rather than dropping it.
  defp describe(entry) do
    entry
    |> Map.drop([:timestamp, "timestamp"])
    |> Enum.map(fn {key, value} -> "#{key}: #{to_string_safe(value)}" end)
    |> Enum.join(", ")
  end

  defp value(entry, key) when is_map(entry) do
    Map.get(entry, key) || Map.get(entry, Atom.to_string(key))
  end

  defp to_string_safe(value) when is_binary(value), do: value

  defp to_string_safe(value) do
    if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
  end

  defp sort_newest_first(entries) do
    {dated, undated} = Enum.split_with(entries, &(&1.at != nil))

    # Reversed first: the sort is stable, so entries that tie (two writes in
    # one second, or a date-only stamp on the same day) put the later-stored,
    # newer one on top.
    sorted = dated |> Enum.reverse() |> Enum.sort(&(compare(&1.at, &2.at) != :lt))
    sorted ++ undated
  end

  # Full timestamps when both have one (QA B-048: a day's edits are minutes
  # apart); otherwise by day.
  defp compare(%DateTime{} = left, %DateTime{} = right), do: DateTime.compare(left, right)

  defp compare(left, right) do
    case {Dates.to_date(left), Dates.to_date(right)} do
      {%Date{} = left, %Date{} = right} -> Date.compare(left, right)
      _unparseable -> :eq
    end
  end
end
