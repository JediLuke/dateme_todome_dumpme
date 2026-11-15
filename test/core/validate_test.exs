defmodule TodoMe.Core.ValidateTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Validate

  test "requires a nonblank title" do
    assert Validate.new_todo_form(%{title: ""}) == {:error, "Title is required"}
    assert Validate.new_todo_form(%{title: "  \n"}) == {:error, "Title is required"}
    assert Validate.new_todo_form(%{title: "Ship it"}) == :ok
  end

  # QA B-226: format characters (zero-width space, direction marks, a BOM,
  # a soft hyphen) draw nothing, and `String.trim/1` keeps them.
  test "a title of only invisible characters is blank" do
    for t <- ["\u200B", "\u200F\uFEFF ", "\u00AD", "\u00A0\u3000", " \u200B\n\u200E "] do
      assert Validate.blank?(t), inspect(t)
      assert Validate.new_todo_form(%{title: t}) == {:error, "Title is required"}
      assert Validate.title(t) == ""
    end

    for t <- ["Ship it", "\u200Bx", "👩\u200D💻", "שלום"] do
      refute Validate.blank?(t), inspect(t)
      assert Validate.new_todo_form(%{title: t}) == :ok
    end
  end

  # QA B-071: a two-line paste into the one-line title field.
  test "a title is one line: newlines become a space, the ends are trimmed" do
    assert Validate.title("line one\nline two end") == "line one line two end"
    assert Validate.title("  a \r\n  b\n\nc  ") == "a b c"
    assert Validate.title("  Ship it ") == "Ship it"
    assert Validate.title("no  change   inside") == "no  change   inside"
  end

  # QA B-112: a two-line paste into the search bar. The ends are kept: a
  # space typed after a word is still there when the next word comes.
  test "printable drops a zero-width space, a word joiner and a BOM (QA B-449)" do
    assert Validate.printable("co\u200Bbalt \uFEFFrent wo\u2060rd") == "cobalt rent word"
    # Characters that change how other text is drawn stay (QA Q-076).
    assert Validate.printable("a\u200Db\u200Cc\u200Fd\u202Ee\u00ADf") ==
             "a\u200Db\u200Cc\u200Fd\u202Ee\u00ADf"
  end

  test "printable makes any line break a newline and drops other controls" do
    assert Validate.printable("one\r\ntwo\rthree\vfour\ffive") == "one\ntwo\nthree\nfour\nfive"
    assert Validate.printable("a\u0085b\u2028c\u2029d") == "a\nb\nc\nd"
    assert Validate.printable("Ring \athe\e bell\d\0\x01\x1F") == "Ring the bell"
    assert Validate.printable("C1\u0080\u009F end") == "C1 end"
    assert Validate.printable("tab\tkept\nline") == "tab\tkept\nline"
    assert Validate.printable("Écrire ☕") == "Écrire ☕"
    assert Validate.printable("") == ""
  end

  test "one_line flattens newlines and keeps the ends" do
    assert Validate.one_line("Water the\nplants") == "Water the plants"
    assert Validate.one_line("a \r\n  b\n\nc") == "a b c"
    assert Validate.one_line("tag: ") == "tag: "
    assert Validate.one_line(" lead") == " lead"
    assert Validate.one_line("") == ""
  end
end
