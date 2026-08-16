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

  alias TodoMe.Core.Dates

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

  @doc "A short `YYYY-MM-DD` stamp for an entry, or `nil` when it has no date."
  @spec stamp(entry()) :: String.t() | nil
  def stamp(%{at: nil}), do: nil

  def stamp(%{at: at}) do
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

    sorted =
      Enum.sort(dated, fn a, b ->
        case {Dates.to_date(a.at), Dates.to_date(b.at)} do
          {%Date{} = left, %Date{} = right} -> Date.compare(left, right) != :lt
          _unparseable -> true
        end
      end)

    sorted ++ undated
  end
end
