defmodule TodoMe.DayRolloverSpex do
  @moduledoc """
  When the day turns, the list is reckoned from the new day without anyone
  editing anything first.

  From QA B-052 (shift 20261013-142001): the store refreshed `today` only on a
  cast, so an app left open overnight kept yesterday's Overdue, This week and
  `due:today` results until the next edit.

  Midnight is stood in for by the zone setting: the spex moves the app's clock
  to a zone on another date, lets the store reckon that day, then puts the
  clock back *without telling the store*, which is exactly what the night does.
  The reset puts the zone back to the system clock, so the shift comes after
  it, and a search typed into the bar is what makes the store reckon it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  # Always 24 hours apart, so at any moment one of them is on another date
  # from the machine's.
  @zones ["Pacific/Honolulu", "Pacific/Kiritimati"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    original = Application.get_env(:todo_me, :time_zone)

    on_exit(fn ->
      case original do
        nil -> Application.delete_env(:todo_me, :time_zone)
        zone -> Application.put_env(:todo_me, :time_zone, zone)
      end
    end)

    :ok
  end

  spex "Day rollover", description: "the store follows the clock past midnight", tags: [:dates] do
    scenario "the day turns while the app is open and idle" do
      given_ "the store has reckoned a day that is not the machine's", context do
        {{year, month, day}, _time} = :calendar.local_time()
        local = Date.new!(year, month, day)

        {zone, other} =
          @zones
          |> Enum.map(fn zone -> {zone, zone |> DateTime.now!() |> DateTime.to_date()} end)
          |> Enum.find(fn {_zone, date} -> date != local end)

        AppReset.reset!()
        AppReset.reset_view!()
        Application.put_env(:todo_me, :time_zone, zone)

        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("leaking")

        assert AppReset.wait_for_todos(fn _ ->
                 published_today() == other and published_search() == "leaking"
               end),
               "the store never reckoned #{other}: #{inspect(published_today())}"

        {:ok, Map.merge(context, %{local: local, other: other})}
      end

      when_ "the clock moves on to the machine's day and nothing is edited", context do
        Application.put_env(:todo_me, :time_zone, :system)
        {:ok, context}
      end

      then_ "the published snapshot is reckoned from the new day", context do
        assert AppReset.wait_for_todos(fn _ -> published_today() == context.local end, 5_000),
               "today stayed #{inspect(published_today())}; the clock says #{context.local}"

        {:ok, context}
      end
    end
  end

  defp published_search do
    case Scenic.PubSub.get(:radix_todos) do
      %{search: search} -> search
      _none -> :unpublished
    end
  end

  defp published_today do
    case Scenic.PubSub.get(:radix_todos) do
      %{today: today} -> today
      _none -> :unpublished
    end
  end
end
