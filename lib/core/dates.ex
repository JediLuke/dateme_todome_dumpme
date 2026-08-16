defmodule TodoMe.Core.Dates do
  @moduledoc "Safe date normalization for potentially malformed real-world TidBits."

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

  def to_date(%DateTime{} = datetime), do: DateTime.to_date(datetime)
  def to_date(%Date{} = date), do: date
  def to_date(nil), do: nil
  def to_date(value), do: value |> parse() |> to_date()

  def week_range(today \\ Date.utc_today()) do
    start_date = Date.beginning_of_week(today, :sunday)
    %{start: start_date, end: Date.add(start_date, 6)}
  end

  def month_range(today \\ Date.utc_today()) do
    %{start: Date.beginning_of_month(today), end: Date.end_of_month(today)}
  end

  def next_days_range(days, today \\ Date.utc_today()) when is_integer(days) and days >= 0 do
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

  def overdue?(%Memelex.TidBit{} = tidbit, today \\ Date.utc_today()) do
    case due_date(tidbit) |> to_date() do
      %Date{} = due ->
        Date.compare(due, today) == :lt

      nil ->
        planned_overdue?(tidbit, today)
    end
  end

  defp planned_overdue?(%Memelex.TidBit{meta: meta} = tidbit, today) do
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
