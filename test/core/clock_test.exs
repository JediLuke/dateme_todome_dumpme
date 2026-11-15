defmodule TodoMe.Core.ClockTest do
  # Not async: one case sets the session's zone in the application env.
  use ExUnit.Case, async: false

  alias TodoMe.Core.{Clock, Dates, History}

  # `--no-start` leaves the zone database down; the app starts it.
  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:tzdata)
    :ok
  end

  # QA B-095: a timestamp's day is the user's day, not UTC's. In Perth,
  # 16:53Z on the 13th is 00:53 on the 14th.
  describe "local_date/2" do
    test "puts a UTC timestamp on the day it was in the zone" do
      at = ~U[2026-10-13 16:53:53Z]

      assert Clock.local_date(at, "Australia/Perth") == ~D[2026-10-14]
      assert Clock.local_date(at, "UTC") == ~D[2026-10-13]
      assert Clock.local_date(~U[2026-10-14 03:00:00Z], "America/Los_Angeles") == ~D[2026-10-13]
    end

    test "the system clock gives a date" do
      assert %Date{} = Clock.local_date(~U[2026-10-13 16:53:53Z], :system)
    end
  end

  # QA Q-034: History lines show the time as well, in the same zone.
  describe "local_datetime/2" do
    test "puts a UTC timestamp at the wall-clock time it was in the zone" do
      at = ~U[2026-10-13 16:53:53Z]

      assert Clock.local_datetime(at, "Australia/Perth") == ~N[2026-10-14 00:53:53]
      assert Clock.local_datetime(at, "UTC") == ~N[2026-10-13 16:53:53]
    end

    test "the system clock gives a date and time" do
      assert %NaiveDateTime{} = Clock.local_datetime(~U[2026-10-13 16:53:53Z], :system)
    end
  end

  describe "in the chosen zone" do
    setup do
      original = Application.get_env(:todo_me, :time_zone)
      Clock.put_time_zone("Australia/Perth")

      on_exit(fn ->
        case original do
          nil -> Application.delete_env(:todo_me, :time_zone)
          zone -> Application.put_env(:todo_me, :time_zone, zone)
        end
      end)
    end

    test "Created, Modified and History lines read the local day" do
      assert Dates.to_date("2026-10-13T16:53:53.232197Z") == ~D[2026-10-14]
      assert Dates.to_date("2026-10-13 16:53:53.232197Z") == ~D[2026-10-14]

      assert History.stamp(%{at: Dates.parse("2026-10-13T16:53:53Z"), text: "Created"}) ==
               "2026-10-14 00:53"

      # A plain date has no zone to move through.
      assert Dates.to_date("2026-10-13") == ~D[2026-10-13]
    end
  end
end
