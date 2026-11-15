defmodule TodoMe.Core.Clock do
  @moduledoc """
  What day it is — in one place, in the user's zone.

  Every date query in Core ("overdue", "this week", "due today") and the
  calendar's notion of today used to call `Date.utc_today/0`. In Melbourne
  that is yesterday for the first ten hours of every day, which is how the
  calendar came to highlight the wrong square (found by hand-QA on
  2026-09-28, the morning after a system-zone change).

  The zone is a setting: `:system` (the machine's clock, the default) or an
  IANA name from `zones/0`, chosen from the Settings menu and held in the
  application environment so that a pure query function can ask for today
  without being handed it by every caller. Persisting it is the settings
  file's job, not this module's.
  """

  @system :system

  # A curated list rather than the whole IANA database: a menu needs to fit
  # on a screen, and anyone whose zone is missing has the system default.
  @zones [
    "UTC",
    "Pacific/Auckland",
    "Australia/Sydney",
    "Australia/Melbourne",
    "Australia/Brisbane",
    "Australia/Adelaide",
    "Australia/Perth",
    "Asia/Tokyo",
    "Asia/Singapore",
    "Asia/Kolkata",
    "Europe/London",
    "Europe/Berlin",
    "Europe/Paris",
    "America/New_York",
    "America/Chicago",
    "America/Denver",
    "America/Los_Angeles",
    "Pacific/Honolulu"
  ]

  @doc "The zone names the Settings menu offers, besides the system clock."
  def zones, do: @zones

  @doc "`:system` or a zone name from `zones/0`."
  def valid?(@system), do: true
  def valid?(zone) when is_binary(zone), do: zone in @zones
  def valid?(_other), do: false

  @doc "The configured zone: `:system` unless one has been chosen."
  def time_zone, do: Application.get_env(:todo_me, :time_zone, @system)

  @doc "Chooses the zone for this session. Raises on a zone `zones/0` does not list."
  def put_time_zone(zone) do
    if valid?(zone),
      do: Application.put_env(:todo_me, :time_zone, zone),
      else: raise(ArgumentError, "unknown time zone #{inspect(zone)}")
  end

  @doc "Today in the configured zone."
  def today, do: today(time_zone())

  @doc "Today in `zone`; the system clock when the zone database cannot answer."
  def today(@system) do
    {{year, month, day}, _time} = :calendar.local_time()
    Date.new!(year, month, day)
  end

  def today(zone) when is_binary(zone) do
    case DateTime.now(zone) do
      {:ok, now} -> DateTime.to_date(now)
      {:error, _reason} -> today(@system)
    end
  end

  @doc """
  The day a timestamp fell on in the configured zone (or `zone`).

  Memelex stamps `created`, `modified` and history in UTC; their UTC day is
  yesterday for the first hours of every day east of Greenwich, so a TODO
  made this morning said it was made yesterday (QA B-095).
  """
  def local_date(%DateTime{} = at), do: local_date(at, time_zone())

  def local_date(%DateTime{} = at, @system) do
    {:ok, utc} = DateTime.shift_zone(at, "Etc/UTC")

    {{year, month, day}, _time} =
      :calendar.universal_time_to_local_time(NaiveDateTime.to_erl(DateTime.to_naive(utc)))

    Date.new!(year, month, day)
  end

  def local_date(%DateTime{} = at, zone) when is_binary(zone) do
    case DateTime.shift_zone(at, zone) do
      {:ok, local} -> DateTime.to_date(local)
      {:error, _reason} -> local_date(at, @system)
    end
  end

  @doc """
  The wall-clock date and time a timestamp fell on in the configured zone
  (or `zone`): History lines show the minute, not only the day (QA Q-034).
  """
  def local_datetime(%DateTime{} = at), do: local_datetime(at, time_zone())

  def local_datetime(%DateTime{} = at, @system) do
    {:ok, utc} = DateTime.shift_zone(at, "Etc/UTC")

    utc
    |> DateTime.to_naive()
    |> NaiveDateTime.to_erl()
    |> :calendar.universal_time_to_local_time()
    |> NaiveDateTime.from_erl!()
  end

  def local_datetime(%DateTime{} = at, zone) when is_binary(zone) do
    case DateTime.shift_zone(at, zone) do
      {:ok, local} -> DateTime.to_naive(local)
      {:error, _reason} -> local_datetime(at, @system)
    end
  end

  @doc "A menu label for a zone."
  def label(@system), do: "System clock"
  def label(zone) when is_binary(zone), do: String.replace(zone, "_", " ")
end
