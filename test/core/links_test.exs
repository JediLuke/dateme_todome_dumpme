defmodule TodoMe.Core.LinksTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Links

  @a "0b6f5c1e-4a7d-4c55-9a51-2f0e7d1c9a10"
  @b "9e2d7f40-1c3b-4b8a-8f6e-5d4c3b2a1f09"

  describe "segments (B-075 piece 1)" do
    test "splits a description into text and links, in order" do
      text = "Ask [Call the dentist](memex://#{@a}) first, then [Pay rent](memex://#{@b})."

      assert Links.segments(text) == [
               {:text, "Ask "},
               {:link, %{text: "Call the dentist", uuid: @a}},
               {:text, " first, then "},
               {:link, %{text: "Pay rent", uuid: @b}},
               {:text, "."}
             ]
    end

    test "plain text is one text segment; nothing is no segments" do
      assert Links.segments("no links here") == [{:text, "no links here"}]
      assert Links.segments("") == []
      assert Links.segments(nil) == []
    end

    test "a link alone, and links back to back, leave no empty text" do
      assert Links.segments("[A](memex://#{@a})[B](memex://#{@b})") == [
               {:link, %{text: "A", uuid: @a}},
               {:link, %{text: "B", uuid: @b}}
             ]
    end

    test "only what memelex counts as a link is one" do
      # memelex's LinkParser: a 36-character lowercase hex uuid after
      # memex://, and display text without `]`. Anything else is text, so
      # the pane never draws a link that memelex has no mention for.
      for text <- [
            "[A](memex://not-a-uuid)",
            "[A](memex://#{String.upcase(@a)})",
            "[A](https://example.com)",
            "[A] (memex://#{@a})",
            "[[A]]"
          ] do
        assert Links.segments(text) == [{:text, text}], text
      end

      # A stray `[` earlier on is in memelex's match, so it is still one
      # link to the same uuid; but what the user typed up to the link's own
      # `[` stays text, or the viewer, which draws the target's title, hid
      # it (QA B-339).
      assert Links.segments("x [y [A](memex://#{@a})") == [
               {:text, "x [y "},
               {:link, %{text: "A", uuid: @a}}
             ]
    end

    test "brackets typed before a link stay text (B-339)" do
      assert Links.segments("[[[Water](memex://#{@a}) see") == [
               {:text, "[["},
               {:link, %{text: "Water", uuid: @a}},
               {:text, " see"}
             ]

      assert Links.segments("[[](memex://#{@a})") == [
               {:text, "["},
               {:link, %{text: "", uuid: @a}}
             ]

      assert Links.uuids("x [y [A](memex://#{@a})") == [@a]
    end

    test "the text round-trips: the segments rebuild the description" do
      text = "a\n[Ünïcode ☕](memex://#{@a})\n\nb [x] c [[ü [[B](memex://#{@b})"

      rebuilt =
        text
        |> Links.segments()
        |> Enum.map_join(fn
          {:text, t} -> t
          {:link, %{text: t, uuid: u}} -> Links.link(t, u)
        end)

      assert rebuilt == text
    end
  end

  describe "link (B-075 piece 1)" do
    test "writes the memex form, which segments reads back" do
      assert Links.link("Pay rent", @a) == "[Pay rent](memex://#{@a})"

      assert Links.segments(Links.link("Pay rent", @a)) == [
               {:link, %{text: "Pay rent", uuid: @a}}
             ]
    end

    test "a title with brackets still makes one link" do
      link = Links.link("Fix [urgent] bug", @a)
      assert [{:link, %{uuid: @a, text: text}}] = Links.segments(link)
      refute text =~ "]"
    end

    test "an empty title still makes a clickable link" do
      assert [{:link, %{uuid: @a, text: text}}] = Links.segments(Links.link("", @a))
      assert text != ""
      assert [{:link, %{uuid: @a}}] = Links.segments(Links.link(nil, @a))
    end
  end

  test "uuids lists each target once, in order" do
    text = "[A](memex://#{@a}) [B](memex://#{@b}) [A again](memex://#{@a})"
    assert Links.uuids(text) == [@a, @b]
    assert Links.uuids(nil) == []
  end

  describe "open_query: the `[[` the caret is in (B-075 piece 3)" do
    test "finds what follows `[[` up to the caret, with both ends" do
      assert Links.open_query("see [[leak", {1, 11}) ==
               %{query: "leak", from: {1, 5}, to: {1, 11}}

      assert Links.open_query("[[", {1, 3}) == %{query: "", from: {1, 1}, to: {1, 3}}
    end

    test "reads only the caret's line, up to the caret" do
      text = "first [[old\nsecond [[tap and more"
      assert Links.open_query(text, {2, 13}) == %{query: "tap", from: {2, 8}, to: {2, 13}}
      assert Links.open_query(text, {2, 7}) == nil
    end

    test "columns count graphemes, as the TextField does" do
      assert Links.open_query("☕é [[mo", {1, 8}) == %{query: "mo", from: {1, 4}, to: {1, 8}}
    end

    test "a closed bracket, a finished link or no `[[` is not a query" do
      assert Links.open_query("[[done]] x", {1, 11}) == nil
      assert Links.open_query("[Tap](memex://#{@a}) ok", {1, 46}) == nil
      assert Links.open_query("one [ bracket", {1, 14}) == nil
      assert Links.open_query("", {1, 1}) == nil
    end

    test "a `[[` typed inside a link's display text is not a query (B-199)" do
      # A pick there would nest a link in it and break the old one.
      assert Links.open_query("[Pay[[wri the bill](memex://#{@a})", {1, 10}) == nil
      assert Links.open_query("[Pay[[wri\nthe bill](memex://#{@a})", {1, 10}) == nil
      assert Links.open_query("x [[cob](memex://#{@a})", {1, 8}) == nil
    end

    test "a `[[` before a link, or after one, is still a query" do
      assert Links.open_query("[[cob [Tap](memex://#{@a})", {1, 6}) ==
               %{query: "cob", from: {1, 1}, to: {1, 6}}

      assert Links.open_query("[[cob[Tap](memex://#{@a})", {1, 6}) ==
               %{query: "cob", from: {1, 1}, to: {1, 6}}

      assert Links.open_query("[Tap](memex://#{@a}) [[cob", {1, 58}) ==
               %{query: "cob", from: {1, 53}, to: {1, 58}}
    end

    test "the last `[[` before the caret wins" do
      assert Links.open_query("[[[foo", {1, 7}) == %{query: "foo", from: {1, 2}, to: {1, 7}}
    end

    test "a caret past its line's end reads as the end (B-267)" do
      # 👍 then 🏽 typed one codepoint at a time make one grapheme, but the
      # TextField counts a column for each.
      assert Links.open_query("ok 👍🏽 [[cob", {1, 12}) ==
               %{query: "cob", from: {1, 6}, to: {1, 11}}

      assert Links.open_query("👍🏽 [[cob\nnext", {1, 9}) ==
               %{query: "cob", from: {1, 3}, to: {1, 8}}
    end

    test "a caret outside the text is not a query" do
      assert Links.open_query("[[x", {3, 1}) == nil
      assert Links.open_query("[[x", {1, 0}) == nil
      assert Links.open_query(nil, {1, 1}) == nil
    end
  end

  describe "candidates: what the picker lists (B-075 piece 3)" do
    @todos [
      %{uuid: "s", title: "Fix the leaking tap", status: "todo"},
      %{uuid: "d", title: "Fix the tap washer", status: "done"},
      %{uuid: "o", title: "Fix the tap for good", status: "todo"},
      %{uuid: "x", title: "Fix the tap, deleted", status: "todo", deleted?: true},
      %{uuid: "n", title: "Water the plants", status: "todo"}
    ]

    test "matches titles as the duplicate list does, never the TODO itself or a deleted one" do
      uuids = for t <- Links.candidates(@todos, "s", "fix the tap"), do: t.uuid
      assert uuids == ["o", "d"]
    end

    test "open TODOs come before done ones, and a short query lists nothing" do
      assert %{uuid: "d"} = List.last(Links.candidates(@todos, nil, "tap"))
      assert Links.candidates(@todos, "s", "fi") == []
      assert length(Links.candidates(@todos, "s", "fix the tap", limit: 1)) == 1
    end

    # QA B-262: "open first" sorted the whole match list, so five open
    # TODOs matching two of three words pushed a done TODO typed in full
    # off the list. Open first now only orders TODOs that match as closely.
    test "a done TODO typed in full comes before open ones that match less" do
      done = %{uuid: "done", title: "Renew car insurance", status: "done"}

      open =
        for thing <- ~w(tax loan lease rego warranty),
            do: %{uuid: thing, title: "Renew car " <> thing, status: "todo"}

      assert [%{uuid: "done"} | _] = Links.candidates([done | open], nil, "renew car insurance")
    end

    # QA B-263: a space after the part-word "15" dropped it, so the list
    # went back to "Bulk row 001", alphabetically, as "bulk row" matched.
    test "a space after a part-word keeps what the part-word found" do
      rows =
        for n <- 1..300,
            do: %{uuid: "#{n}", title: "Bulk row #{String.pad_leading("#{n}", 3, "0")}"}

      assert [%{title: "Bulk row 150"} | _] = Links.candidates(rows, nil, "Bulk row 15 ")
    end
  end

  describe "linked_from: the TODOs whose descriptions link here (B-075 piece 4)" do
    test "lists live TODOs that mention it, in backlink order, and nothing else" do
      todo = %{
        uuid: @a,
        backlinks: [
          %{uuid: "late", kind: "mentions", title: "Late"},
          %{uuid: "kid", kind: "subtask_of", title: "Kid"},
          %{uuid: "note", kind: "mentions", title: "A memex note"},
          %{uuid: "gone", kind: "mentions", title: "Gone"},
          %{uuid: "early", kind: "mentions", title: "Early"},
          %{uuid: "early", kind: "mentions", title: "Early"}
        ]
      }

      all = [
        %{uuid: "early", title: "Early"},
        %{uuid: "late", title: "Late"},
        %{uuid: "kid", title: "Kid"},
        %{uuid: "gone", title: "Gone", deleted?: true},
        todo
      ]

      assert for(t <- Links.linked_from(all, todo), do: t.uuid) == ["late", "early"]
    end

    test "a TODO with no backlinks, or none loaded, is linked from nothing" do
      assert Links.linked_from([], %{uuid: @a, backlinks: []}) == []
      assert Links.linked_from([], %{uuid: @a}) == []
      assert Links.linked_from([], nil) == []
    end
  end

  describe "complete: the picked link replaces the query (B-075 piece 3)" do
    test "swaps `[[query` for the link and puts the caret after it" do
      text = "see [[leak today"
      query = Links.open_query(text, {1, 11})
      link = "[Fix the tap](memex://#{@a})"

      assert Links.complete(text, query, "Fix the tap", @a) ==
               {"see #{link} today", {1, 5 + String.length(link)}}
    end

    test "leaves the other lines alone" do
      text = "top\nmid [[ta\nend"
      query = Links.open_query(text, {2, 9})
      {new_text, caret} = Links.complete(text, query, "Tap", @b)

      assert new_text == "top\nmid [Tap](memex://#{@b})\nend"
      assert caret == {2, 5 + String.length("[Tap](memex://#{@b})")}
      assert Links.uuids(new_text) == [@b]
    end

    test "the caret column counts graphemes" do
      text = "☕ [[x"
      {new_text, {1, col}} = Links.complete(text, Links.open_query(text, {1, 6}), "☕ cup", @a)
      assert String.slice(new_text, 0, col - 1) == "☕ [☕ cup](memex://#{@a})"
    end
  end
end
