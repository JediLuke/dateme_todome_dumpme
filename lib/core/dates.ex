defmodule TodoMe.Core.Dates do
  @moduledoc """
  Safe date normalization for potentially malformed real-world TidBits.

  Every "today" default comes from `TodoMe.Core.Clock`, never `Date.utc_today/0`.
  """

  alias TodoMe.Core.Clock

  def parse(nil), do: nil
  def parse(%Date{} = date), do: date
  def parse(%DateTime{} = datetime), do: datetime

  def parse(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} ->
        datetime

      {:error, _reason} ->
        case Date.from_iso8601(value) do
          {:ok, date} -> date
          {:error, _reason} -> nil
        end
    end
  end

  def parse(_value), do: nil

  # A timestamp's day is the user's day, in `Clock`'s zone (QA B-095).
  def to_date(%DateTime{} = datetime), do: Clock.local_date(datetime)
  def to_date(%Date{} = date), do: date
  def to_date(nil), do: nil
  def to_date(value), do: value |> parse() |> to_date()

  def week_range(today \\ Clock.today()) do
    start_date = Date.beginning_of_week(today, :sunday)
    %{start: start_date, end: Date.add(start_date, 6)}
  end

  def month_range(today \\ Clock.today()) do
    %{start: Date.beginning_of_month(today), end: Date.end_of_month(today)}
  end

  def next_days_range(days, today \\ Clock.today()) when is_integer(days) and days >= 0 do
    %{start: today, end: Date.add(today, days)}
  end

  def due_date(%Memelex.TidBit{meta: meta}), do: meta_value(meta, "due_date") |> parse()

  def planned_date(%Memelex.TidBit{meta: meta}) do
    case meta_value(meta, "planned_date") do
      %{"the_week_beginning_on" => value} -> parse(value)
      value -> parse(value)
    end
  end

  def action_date(%Memelex.TidBit{} = tidbit), do: due_date(tidbit) || planned_date(tidbit)

  def due_date_string(%Memelex.TidBit{} = tidbit), do: date_string(due_date(tidbit))
  def planned_date_string(%Memelex.TidBit{} = tidbit), do: date_string(planned_date(tidbit))

  def overdue?(%Memelex.TidBit{} = tidbit, today \\ Clock.today()) do
    case due_date(tidbit) |> to_date() do
      %Date{} = due ->
        Date.compare(due, today) == :lt

      nil ->
        planned_overdue?(tidbit, today)
    end
  end

  @doc """
  What a TODO's action date (due, else planned) says today, for a label:
  `{:overdue | :today | :due | :planned, text}`, or nil with no date.

  Only an open TODO (`open?`) is overdue or "due today"; a done or cancelled
  one just names its date. A week plan reads as the week (QA B-080).
  """
  def cue(%Memelex.TidBit{} = tidbit, open? \\ true, today \\ Clock.today()) do
    overdue? = open? and overdue?(tidbit, today)

    case {due_date(tidbit) |> to_date(), planned_label(tidbit)} do
      {nil, nil} -> nil
      {nil, planned} when overdue? -> {:overdue, "overdue " <> planned}
      {nil, planned} -> {:planned, "planned " <> planned}
      {_due, _planned} when overdue? -> {:overdue, "overdue " <> due_date_string(tidbit)}
      {^today, _planned} when open? -> {:today, "due today"}
      {_due, _planned} -> {:due, "due " <> due_date_string(tidbit)}
    end
  end

  @doc "The planned date as an ISO day, or `\"week of <Sunday>\"` for a week plan."
  def planned_label(%Memelex.TidBit{meta: meta} = tidbit) do
    case {meta_value(meta, "planned_date"), planned_date_string(tidbit)} do
      {_value, nil} -> nil
      {%{"the_week_beginning_on" => _sunday}, iso} -> "week of " <> iso
      {_value, iso} -> iso
    end
  end

  @doc """
  The days a plan covers, as a `%{start:, end:}` range: its one day, or a week
  plan's Sunday to Saturday. A range filter overlaps it, so the week of
  Sep 27 is planned for October too (QA B-365). Nil with no plan.
  """
  def planned_span(%Memelex.TidBit{meta: meta} = tidbit) do
    case {meta_value(meta, "planned_date"), tidbit |> planned_date() |> to_date()} do
      {_value, nil} -> nil
      {%{"the_week_beginning_on" => _value}, sunday} -> %{start: sunday, end: Date.add(sunday, 6)}
      {_value, day} -> %{start: day, end: day}
    end
  end

  @doc "Do two `%{start:, end:}` ranges share a day?"
  def overlaps?(%{start: first, end: last}, %{start: other_first, end: other_last}),
    do: Date.compare(first, other_last) != :gt and Date.compare(last, other_first) != :lt

  @doc "Is the planned date past? A week plan only once its week is over."
  def planned_overdue?(%Memelex.TidBit{meta: meta} = tidbit, today \\ Clock.today()) do
    case meta_value(meta, "planned_date") do
      %{"the_week_beginning_on" => _value} ->
        compare_before?(planned_date(tidbit), week_range(today).start)

      _value ->
        compare_before?(planned_date(tidbit), today)
    end
  end

  defp compare_before?(value, date) do
    case to_date(value) do
      %Date{} = parsed -> Date.compare(parsed, date) == :lt
      nil -> false
    end
  end

  defp date_string(nil), do: nil
  defp date_string(value), do: value |> to_date() |> Date.to_iso8601()

  defp meta_value([meta | _rest], key) when is_map(meta), do: Map.get(meta, key)
  defp meta_value(_meta, _key), do: nil
end
