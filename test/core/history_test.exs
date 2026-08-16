defmodule TodoMe.Core.HistoryTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.History
  alias TodoMe.TestSupport.TidBitFactory

  defp with_history(history), do: TidBitFactory.build(%{history: history})

  test "reads the in-process shape (atom keys, DateTime stamp)" do
    todo = with_history([%{timestamp: ~U[2026-08-01 09:00:00Z], log: "created"}])
    assert [%{text: "created"} = entry] = History.entries(todo)
    assert History.stamp(entry) == "2026-08-01"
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
end
