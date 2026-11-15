defmodule TodoMe.Core.SimilarTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Similar
  alias TodoMe.TestSupport.TidBitFactory

  defp todo(title, status \\ nil), do: TidBitFactory.build(%{title: title, status: status})

  defp titles(draft, todos, opts \\ []),
    do: draft |> Similar.titles(todos, opts) |> Enum.map(& &1.title)

  setup do
    todos = [
      todo("Call the dentist"),
      todo("Call mum"),
      todo("Call mum about the boiler and the gutters"),
      todo("Water the plants", "done"),
      todo("Renew passport", "cancelled"),
      todo("Buy bread")
    ]

    {:ok, todos: todos}
  end

  test "nothing until about three characters are typed", %{todos: todos} do
    assert titles("", todos) == []
    assert titles("ca", todos) == []
    assert titles("  ca  ", todos) == []
    assert titles(nil, todos) == []
    assert titles("cal", todos) != []
  end

  test "case-insensitive, on words, the last word still being typed", %{todos: todos} do
    assert titles("CALL THE DEN", todos) == ["Call the dentist"]
    assert titles("water the pl", todos) == ["Water the plants"]
    # A finished word (a space after it) is no longer a prefix.
    assert titles("water the pl ", todos) == []
  end

  test "only the last word matches as a prefix", %{todos: todos} do
    assert titles("bu bread", todos) == []
    assert titles("buy bre", todos) == ["Buy bread"]
  end

  test "a new word that matches nothing yet doesn't empty the list", %{todos: todos} do
    call = ["Call mum", "Call the dentist", "Call mum about the boiler and the gutters"]
    assert titles("call", todos) == call
    assert titles("call t", todos) == call
    assert titles("call xyz", todos) == call
    # Finished, it's a real word that no title has.
    assert titles("call xyz ", todos) == []
    # A last word that does bite narrows at once.
    assert titles("call d", todos) == call
    assert titles("call de", todos) == ["Call the dentist"]
  end

  test "a last word that matches nothing still ranks the titles it nearly matches" do
    # QA B-126: "eggz" bites no title, so it is left out, and every "Buy …"
    # title then ties; "Buy eggs" must not lose that tie to the alphabet.
    buys = for item <- ~w(apples bananas bread butter cheese eggs milk), do: todo("Buy #{item}")
    assert hd(titles("buy eggz", buys)) == "Buy eggs"

    rows = for n <- 1..300, do: todo("Bulk row #{String.pad_leading("#{n}", 3, "0")}")
    assert hd(titles("Bulk row 156a", rows)) == "Bulk row 156"
    # One shared letter is too little to reorder the list under the user.
    assert titles("buy e", buys) == titles("buy ", buys)
  end

  test "closest first: the shorter title the draft accounts for wins", %{todos: todos} do
    assert titles("call mum", todos) == ["Call mum", "Call mum about the boiler and the gutters"]
  end

  test "stopwords never make a match on their own", %{todos: todos} do
    assert titles("the and", todos) == []
    assert titles("fix the gate", todos) == []
  end

  test "a title must match at least half of the draft's real words", %{todos: todos} do
    assert titles("buy milk and eggs", todos) == []
    assert titles("buy bread and eggs", todos) == ["Buy bread"]
  end

  test "one slip of the finger still matches", %{todos: todos} do
    assert titles("call the dentsit", todos) == ["Call the dentist"]
    assert titles("renwe passport", todos) == ["Renew passport"]
    # A different word is not a slip.
    assert titles("water the lawn ", todos) == []
    assert titles("later", todos) == []
  end

  test "done and cancelled TODOs are candidates too", %{todos: todos} do
    assert [%{status: "done"}] = Similar.titles("water plants", todos)
    assert [%{status: "cancelled"}] = Similar.titles("passport", todos)
  end

  test "at most five, or the given limit", %{todos: todos} do
    many = for n <- 1..12, do: todo("Call supplier #{n}")
    assert length(Similar.titles("call supplier", many ++ todos)) == 5
    assert length(Similar.titles("call supplier", many, limit: 2)) == 2
  end

  test "punctuation, emoji and odd titles don't break it" do
    todos = [todo("Fix: the \"gate\" (again)!"), todo(nil), todo("☕ coffee beans"), todo("")]

    assert titles("fix gate", todos) == ["Fix: the \"gate\" (again)!"]
    assert titles("coffee", todos) == ["☕ coffee beans"]
    assert titles("☕☕☕", todos) == []
  end

  # QA B-195: in a picker the query is a fragment of another TODO's title,
  # so a trailing space after a part-word is more likely a slip.
  test "a picker reads a trailing space as finished only if that matches" do
    todos = [todo("Plan the cobalt expedition"), todo("Call the dentist")]

    assert titles("cob ", todos) == []

    assert Enum.map(Similar.picker_titles("cob ", todos), & &1.title) == [
             "Plan the cobalt expedition"
           ]

    assert Enum.map(Similar.picker_titles("   cob  ", todos), & &1.title) == [
             "Plan the cobalt expedition"
           ]

    # A finished word that matches keeps its whole-word reading.
    assert Enum.map(Similar.picker_titles("cobalt ", todos), & &1.title) == [
             "Plan the cobalt expedition"
           ]

    assert Similar.picker_titles("zzz ", todos) == []
  end

  # QA B-376: a title with no letters or digits has no words to match, so
  # no picker could find it; a wordless query matches as plain text.
  test "a picker finds a title of emoji or punctuation by its text" do
    todos = [
      todo("☕☕☕"),
      todo("???"),
      todo("Fix it ??? later"),
      todo("Plan the cobalt expedition", "done")
    ]

    assert Enum.map(Similar.picker_titles("☕☕☕", todos), & &1.title) == ["☕☕☕"]

    assert Enum.map(Similar.picker_titles(" ??? ", todos), & &1.title) == [
             "???",
             "Fix it ??? later"
           ]

    assert Similar.picker_titles("!!!", todos) == []
    # Still three characters or more, as for words.
    assert Similar.picker_titles("☕", todos) == []
    # Words still match as words: no plain-text reading for them.
    assert Enum.map(Similar.picker_titles("cobalt", todos), & &1.title) == [
             "Plan the cobalt expedition"
           ]

    # The New TODO dialog's duplicate list is unchanged.
    assert titles("☕☕☕", todos) == []
  end

  # QA B-263: the other words matching must not hide the slip in the last.
  test "a picker reads a slipped space as a slip beside words that match" do
    todos = [todo("Fix kitchen sink"), todo("Fix kitchen tap"), todo("Fix the car")]

    assert Enum.map(Similar.picker_titles("fix kitchen ta ", todos), & &1.title) ==
             Enum.map(Similar.picker_titles("fix kitchen ta", todos), & &1.title)

    assert hd(Similar.picker_titles("fix kitchen ta ", todos)).title == "Fix kitchen tap"

    rows = for n <- 1..300, do: todo("Bulk row #{String.pad_leading("#{n}", 3, "0")}")

    assert Enum.map(Similar.picker_titles("Bulk row 15 ", rows), & &1.title) ==
             ~w(150 151 152 153 154) |> Enum.map(&"Bulk row #{&1}")

    # A finished word some title has keeps its whole-word reading.
    assert Enum.map(Similar.picker_titles("fix kitchen tap ", todos), & &1.title) == [
             "Fix kitchen tap",
             "Fix kitchen sink"
           ]
  end

  test "a title with the typed word itself comes before one where it is only a prefix" do
    # QA B-284: "plan" listed "Water the plants" first (shorter title, so
    # higher precision), and Enter in a picker took the wrong TODO.
    todos = [todo("Plan the cobalt expedition"), todo("Water the plants")]

    assert titles("plan", todos) == ["Plan the cobalt expedition", "Water the plants"]

    assert Enum.map(Similar.picker_titles("plan", todos, open_first: true), & &1.title) ==
             ["Plan the cobalt expedition", "Water the plants"]

    # Still a prefix match for an unfinished word: "pla" finds both, the
    # shorter title first, as before.
    assert titles("pla", todos) == ["Water the plants", "Plan the cobalt expedition"]
  end

  describe "match_span/2" do
    # QA B-382: a picker row cuts a long title at its edge, so a TODO listed
    # for a word deep in its title showed no sign of why. The row needs to
    # know where the match is to show it.
    test "the first title word a query word matches, in graphemes" do
      title = String.duplicate("filler ", 40) <> "cobalt plans"

      assert Similar.match_span("cobalt", title) == {280, 6}
      # By prefix for the word being typed, and by one slip.
      assert Similar.match_span("cob", title) == {280, 6}
      assert Similar.match_span("dentsit", "Call the dentist") == {9, 7}
      # A finished word the picker read as a slip ("cob ") still shows.
      assert Similar.match_span("cob ", title) == {280, 6}
    end

    test "counts graphemes, not bytes, and keeps the title's own case" do
      assert Similar.match_span("ecrire", "Café ☕ ÉCRIRE la lettre") == nil
      assert Similar.match_span("écrire", "Café ☕ ÉCRIRE la lettre") == {7, 6}
    end

    test "stopwords never match, and no match is nil" do
      assert Similar.match_span("the", "Water the plants") == nil
      assert Similar.match_span("zzz", "Water the plants") == nil
      assert Similar.match_span("", "Water the plants") == nil
      assert Similar.match_span("plants", nil) == nil
    end

    test "a query with no words matches as text (QA B-376)" do
      assert Similar.match_span("???", "Why ??? now") == {4, 3}
      assert Similar.match_span("☕☕☕", "☕☕☕") == {0, 3}
    end
  end

  test "hundreds of TODOs never slow typing" do
    todos =
      for n <- 1..1_000 do
        todo("Task #{n} water the plants and call the dentist about invoice #{rem(n, 37)}")
      end

    {micros, result} = :timer.tc(fn -> Similar.titles("call the dentsit about inv", todos) end)
    assert length(result) == 5
    # Generous: a keystroke must stay well inside a frame or two.
    assert micros < 100_000, "took #{div(micros, 1000)} ms for 1000 TODOs"
  end
end
