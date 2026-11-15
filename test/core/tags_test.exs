defmodule TodoMe.Core.TagsTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Tags

  test "the TODO marker and ISO date tags are not the user's labels" do
    refute Tags.user_tag?("#TODO")
    refute Tags.user_tag?("todo")
    refute Tags.user_tag?("2026-10-13")
    refute Tags.user_tag?(nil)
    assert Tags.user_tag?("errands")
    assert Tags.user_tag?("deep work")
    assert Tags.user_tag?("2026")

    assert Tags.user_tags(["#TODO", "errands", "2026-10-13", "Home"]) == ["errands", "Home"]
    assert Tags.user_tags(nil) == []
  end

  # QA B-068: the details editor saves the whole label set; the marker and
  # the date tags (B-047 / Q-010: a date is not a label) must survive it.
  test "replacing the labels keeps the system tags, in order" do
    tags = ["#TODO", "errands", "2026-10-13", "home"]

    assert Tags.replace_user_tags(tags, ["work", "home"]) ==
             ["#TODO", "2026-10-13", "work", "home"]

    assert Tags.replace_user_tags(tags, []) == ["#TODO", "2026-10-13"]
    assert Tags.replace_user_tags(nil, ["a"]) == ["a"]
  end

  # Q-004: spelling stays as typed; only blanks and exact repeats go.
  test "labels are trimmed and deduplicated as typed, never re-cased" do
    assert Tags.normalize(["  Work ", "work", "Work", "", "   ", nil, "deep work"]) ==
             ["Work", "work", "deep work"]

    # A label can't smuggle in a system tag.
    assert Tags.normalize(["#TODO", "2026-10-13", "ok"]) == ["ok"]
  end

  # QA Q-028 (the user chose option 2): the details editor shows every ISO
  # day as a chip, the Due or Planned day's own included, and removing one
  # removes it. Only the marker stays out of the editor's hands.
  test "the editor's tags are every tag but the marker, ISO days included" do
    tags = ["#TODO", "errands", "2026-10-13", "Home", "todo"]

    assert Tags.editor_tags(tags) == ["errands", "2026-10-13", "Home"]
    assert Tags.editor_tags(nil) == []

    assert Tags.replace_editor_tags(tags, ["errands", "2026-10-20"]) ==
             ["#TODO", "todo", "errands", "2026-10-20"]

    assert Tags.replace_editor_tags(tags, []) == ["#TODO", "todo"]
    # The marker can't be typed in, and blanks and repeats still go.
    assert Tags.replace_editor_tags(["#TODO"], [" a ", "a", "", "#TODO"]) == ["#TODO", "a"]
  end

  test "an edit that removes a day keeps another client's new day (Q-028, B-127)" do
    # Opened with a and a day; the user removed the day; meanwhile a Due
    # date was set elsewhere and tagged its own day.
    assert Tags.merge_edit(["a", "2026-10-13", "2026-11-01"], ["a", "2026-10-13"], ["a"]) ==
             ["a", "2026-11-01"]

    # A day typed into the editor is saved like a label.
    assert Tags.merge_edit(["a"], ["a"], ["a", "2026-12-25"]) == ["a", "2026-12-25"]
  end

  test "an edit's labels merge with what another client wrote meanwhile (QA B-127)" do
    # Opened with a, b; the user removed b and added c; another client added z.
    assert Tags.merge_edit(["a", "b", "z"], ["a", "b"], ["a", "c"]) == ["a", "z", "c"]
    # The other client removed a label the user left alone: it stays gone.
    assert Tags.merge_edit(["b"], ["a", "b"], ["a", "b", "c"]) == ["b", "c"]
    # Both added the same label: once.
    assert Tags.merge_edit(["a", "c"], ["a"], ["a", "c"]) == ["a", "c"]
  end

  # QA Q-043: the tag lists sort like titles, spelling untouched.
  test "the vocabulary is every label once, sorted case-insensitively with accents folded" do
    todos = [
      %{tags: ["#TODO", "zoo", "Work", "2026-10-13"]},
      %{tags: ["errands", "été", "work", "zoo"]},
      %{tags: nil}
    ]

    assert Tags.vocabulary(todos) == ["errands", "été", "Work", "work", "zoo"]
  end
end
