defmodule TodoMe.Core.HistoryTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.History
  alias TodoMe.TestSupport.TidBitFactory

  # `--no-start` leaves the zone database down; stamps shift into a zone.
  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:tzdata)
    :ok
  end

  defp with_history(history), do: TidBitFactory.build(%{history: history})

  test "reads the in-process shape (atom keys, DateTime stamp)" do
    todo = with_history([%{timestamp: ~U[2026-08-01 09:00:00Z], log: "created"}])
    assert [%{text: "created"} = entry] = History.entries(todo)
    assert History.stamp(entry, "UTC") == "2026-08-01 09:00"
  end

  # QA Q-034: every line shows the day and the time, in the Settings zone.
  test "a stamp is the day and the minute in the zone" do
    [entry] = History.entries(with_history([%{timestamp: "2026-10-13T16:53:53Z", log: "x"}]))

    assert History.stamp(entry, "UTC") == "2026-10-13 16:53"
    assert History.stamp(entry, "Australia/Perth") == "2026-10-14 00:53"
  end

  test "an entry stamped with a bare day shows the day alone" do
    [entry] = History.entries(with_history([%{timestamp: "2026-10-13", log: "x"}]))
    assert History.stamp(entry, "UTC") == "2026-10-13"
  end

  test "reads the reloaded shape (ISO8601 string stamp) and string keys" do
    todo =
      with_history([
        %{timestamp: "2026-08-02T10:00:00Z", log: "reloaded"},
        %{"timestamp" => "2026-08-03T10:00:00Z", "log" => "string keys"}
      ])

    assert History.entries(todo) |> Enum.map(& &1.text) == ["string keys", "reloaded"]
  end

  test "reads the oldest bare-string shape" do
    assert History.entries(with_history(["just a line"])) == [%{at: nil, text: "just a line"}]
  end

  test "newest first, with undated entries kept in order at the end" do
    todo =
      with_history([
        "no date one",
        %{timestamp: ~U[2026-01-01 00:00:00Z], log: "old"},
        %{timestamp: ~U[2026-06-01 00:00:00Z], log: "new"},
        "no date two"
      ])

    assert History.entries(todo) |> Enum.map(& &1.text) ==
             ["new", "old", "no date one", "no date two"]
  end

  test "an entry with no log line is described rather than dropped" do
    todo = with_history([%{timestamp: ~U[2026-08-01 09:00:00Z], status: "done"}])
    assert [%{text: "status: done"}] = History.entries(todo)
  end

  # QA B-458: history is JSON, so another client's entry can carry an array.
  # `to_string/1` raised on a list that isn't chardata, and the pane with it.
  test "a JSON array in an entry is shown, never raised on" do
    at = "2026-10-18T10:00:00Z"

    todo =
      with_history([
        %{"timestamp" => at, "log" => "line one\nline two\r\n\tend"},
        %{"timestamp" => at, "changes" => [%{"field" => "title"}, "status"]},
        %{"timestamp" => at, "log" => [%{"a" => 1}]},
        %{"timestamp" => at, "n" => [-1, 99_999_999]},
        %{"timestamp" => at, "log" => ["Title set", "Status set"]}
      ])

    assert [log_strings, n, log_map, changes, lines] =
             Enum.map(History.entries(todo), & &1.text)

    assert changes =~ "changes:"
    assert changes =~ "title"
    assert changes =~ "status"
    assert log_map =~ "a"
    assert n == "n: -1, 99999999"
    assert log_strings == "Title set, Status set"
    # Drawn as one line: a stored newline overprinted the entry below.
    assert lines == "line one line two end"
  end

  test "nil, empty and junk histories are safe" do
    assert History.entries(with_history(nil)) == []
    assert History.entries(with_history([])) == []
    assert History.entries(with_history(["", "  "])) == []
    assert [%{text: text}] = History.entries(with_history([{:weird, :tuple}]))
    assert text =~ "weird"
  end

  test "a malformed timestamp degrades to an undated entry instead of raising" do
    todo = with_history([%{timestamp: "not a date", log: "still shown"}])
    assert [%{at: nil, text: "still shown"} = entry] = History.entries(todo)
    assert History.stamp(entry) == nil
  end

  # QA B-048: TodoMe's edits land minutes apart on one day. Sorting by day
  # alone kept them oldest first, and recent/2 showed the oldest of the day.
  test "newest first within a day, and a tie goes to the later-stored entry" do
    todo =
      with_history([
        %{timestamp: ~U[2026-10-13 09:00:00Z], log: "Created"},
        %{timestamp: "2026-10-13T09:05:00Z", log: "Status: Untriaged → Done"},
        %{timestamp: ~U[2026-10-13 09:07:00Z], log: "Priority: none → P1"},
        %{timestamp: ~U[2026-10-13 09:07:00Z], log: "Due set to 2026-10-20"},
        %{timestamp: ~D[2026-10-12], log: "yesterday"}
      ])

    assert History.entries(todo) |> Enum.map(& &1.text) == [
             "Due set to 2026-10-20",
             "Priority: none → P1",
             "Status: Untriaged → Done",
             "Created",
             "yesterday"
           ]
  end

  test "recent/2 reports how many entries it left behind" do
    todo =
      with_history([
        %{timestamp: ~U[2026-01-01 00:00:00Z], log: "entry 1"},
        %{timestamp: ~U[2026-01-02 00:00:00Z], log: "entry 2"},
        %{timestamp: ~U[2026-01-03 00:00:00Z], log: "entry 3"},
        %{timestamp: ~U[2026-01-04 00:00:00Z], log: "entry 4"},
        %{timestamp: ~U[2026-01-05 00:00:00Z], log: "entry 5"}
      ])

    assert {entries, 3} = History.recent(todo, 2)
    assert Enum.map(entries, & &1.text) == ["entry 5", "entry 4"]
    assert {_all, 0} = History.recent(todo, 50)
  end

  # QA B-158: the pane's "+ N earlier" pages back through these.
  test "page/3 pages back, clamps so the oldest page is full, and counts both sides" do
    todo =
      with_history(
        for day <- 1..5 do
          %{timestamp: DateTime.new!(Date.new!(2026, 1, day), ~T[00:00:00]), log: "entry #{day}"}
        end
      )

    texts = fn {entries, _offset, _older} -> Enum.map(entries, & &1.text) end

    assert {_, 0, 3} = first = History.page(todo, 0, 2)
    assert texts.(first) == ["entry 5", "entry 4"]
    assert {_, 2, 1} = middle = History.page(todo, 2, 2)
    assert texts.(middle) == ["entry 3", "entry 2"]
    assert {_, 3, 0} = last = History.page(todo, 4, 2)
    assert texts.(last) == ["entry 2", "entry 1"]
    assert {_, 0, 3} = History.page(todo, -2, 2)
    assert {[_, _, _, _, _], 0, 0} = History.page(todo, 3, 50)
  end
end
