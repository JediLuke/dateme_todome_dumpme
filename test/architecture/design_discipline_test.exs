defmodule TodoMe.DesignDisciplineTest do
  @moduledoc """
  Design discipline as tests (T-3). Three mistakes a redesign makes cheaply
  and a person notices late:

  1. a colour or a font size written as a literal under `lib/gui` instead of
     a `TodoMe.GUI.Theme` token;
  2. a string literal under `lib/gui` holding a character the app's font
     cannot draw (it renders as an empty box: old B-275's chain symbol);
  3. a text colour drawn on a surface colour at a contrast under WCAG's 4.5.

  The sources are read as Elixir AST, so comments never count and a literal
  is found wherever it sits in an expression.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Theme

  @gui_glob "lib/gui/**/*.ex"
  @theme_file "lib/gui/theme.ex"
  @font_file "assets/fonts/IBMPlexMono-Regular.ttf"

  # ── 1. tokens only ─────────────────────────────────────────────────────────
  #
  # What counts as a colour literal, wherever it is written outside theme.ex:
  #
  #   * the value of `fill:` or `stroke:` (a stroke's colour is the second
  #     element of `{width, colour}`), or of any key whose name says it holds
  #     a colour (`color`, `colour`, `bg`, `background`, `border`, `text`,
  #     `cursor`, `focus`, `thumb`, `active`), in a keyword list or a map;
  #   * when that value is a Scenic named colour atom (`:white`, `:red`, …),
  #     an `{r, g, b}` / `{r, g, b, a}` tuple of integer literals, or a
  #     `"#rrggbb"` string.
  #
  # `:clear` is not a colour decision (it is "draw nothing") and is allowed.
  #
  # What counts as a font-size literal: an integer literal as the value of any
  # key ending in `font_size`.
  #
  # What counts as a spacing literal: a non-zero integer literal as the value
  # of any key whose name has a `padding`, `margin`, `gap` or `spacing` part.
  # Zero is "none", not a spacing decision (`margin: 0` in the details pane).
  # Spacing written as a position (`translate: {x + 12, y}`) is not checked:
  # positions and offsets are integer arithmetic all through the components,
  # and no syntax tells a spacing decision apart from a coordinate.
  # `Theme.space/1` is the token; review keeps it so.
  #
  # Only a literal written as the key's own value is seen. A literal bound to
  # a variable or a module attribute first (`c = {10, 20, 30}; fill: c`, or
  # `@bg {…}`) gets through; none exists today, and review keeps it so.
  #
  # The allow-list: {file, line, why}. Each entry must still match a literal,
  # so a fixed one cannot linger here.
  @literal_allow_list [
    # The contrib IconMenu's glyph size for the toolbar's "≡" menu: a widget
    # option with no Theme size of the same value (18 sits between :body 16
    # and :heading 20). A token for it is the designer's call.
    {"lib/gui/components/tools_bar.ex", "icon_font_size", "contrib IconMenu glyph size"}
  ]

  @colour_keys ~w(fill stroke color colour bg background border text cursor focus thumb active)
  @spacing_keys ~w(padding margin gap spacing)

  test "no colour or font-size literal is written under lib/gui outside theme.ex" do
    found =
      gui_files()
      |> Enum.reject(&(&1 == @theme_file))
      |> Enum.flat_map(&literal_violations/1)

    {allowed, violations} =
      Enum.split_with(found, fn {file, _line, key, _what} ->
        Enum.any?(@literal_allow_list, fn {f, k, _} -> f == file and k == key end)
      end)

    assert violations == [],
           "use a TodoMe.GUI.Theme token instead of these literals:\n" <>
             Enum.map_join(violations, "\n", fn {f, l, k, what} ->
               "  #{f}:#{l}  #{k}: #{what}"
             end)

    for {f, k, why} <- @literal_allow_list do
      assert Enum.any?(allowed, fn {file, _, key, _} -> file == f and key == k end),
             "allow-list entry #{f} #{k} (#{why}) no longer matches a literal: remove it"
    end
  end

  test "the literal scan catches what it says it catches" do
    src = ~S"""
    defmodule X do
      def a, do: [fill: :white, stroke: {1, {10, 20, 30}}, font_size: 14]
      def b, do: %{text_color: "#ff0000", background: {1, 2, 3, 4}, icon_font_size: 18}
      def c, do: [padding: 8, item_gap: 4]
      def ok, do: [fill: :clear, fill: Theme.color(:text), font_size: Theme.font_size(:body),
                   translate: {10, 20}, id: {1, 2, 3}, margin: 0, padding: Theme.space(:sm)]
    end
    """

    keys = src |> violations_in("x.ex") |> Enum.map(fn {_, _, k, _} -> k end)

    assert Enum.sort(keys) ==
             Enum.sort(
               ~w(fill stroke font_size text_color background icon_font_size padding item_gap)
             )
  end

  defp literal_violations(file), do: file |> File.read!() |> violations_in(file)

  defp violations_in(source, file) do
    {:ok, ast} = Code.string_to_quoted(source)

    # A keyword list carries no line of its own: report the last line seen.
    {_, {_line, found}} =
      Macro.prewalk(ast, {nil, []}, fn
        {:%{}, meta, pairs} = node, {_, found} when is_list(pairs) ->
          {node, {meta[:line], check_pairs(pairs, meta[:line], file, found)}}

        {_, meta, _} = node, {line, found} when is_list(meta) ->
          {node, {meta[:line] || line, found}}

        list, {line, found} when is_list(list) ->
          {list, {line, check_pairs(list, line, file, found)}}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp check_pairs(pairs, line, file, acc) do
    Enum.reduce(pairs, acc, fn
      {key, value}, acc when is_atom(key) ->
        name = Atom.to_string(key)

        cond do
          String.ends_with?(name, "font_size") and is_integer(value) ->
            [{file, line, name, inspect(value)} | acc]

          colour_key?(name) and colour_literal(value, key) ->
            [{file, line, name, Macro.to_string(value)} | acc]

          spacing_key?(name) and is_integer(value) and value != 0 ->
            [{file, line, name, inspect(value)} | acc]

          true ->
            acc
        end

      _, acc ->
        acc
    end)
  end

  defp colour_key?(name) do
    parts = String.split(name, "_")
    Enum.any?(@colour_keys, &(&1 in parts))
  end

  defp spacing_key?(name) do
    parts = String.split(name, "_")
    Enum.any?(@spacing_keys, &(&1 in parts))
  end

  # A stroke is `{width, colour}`.
  defp colour_literal({_width, colour}, :stroke), do: colour_literal(colour, :fill)
  defp colour_literal(:clear, _), do: false

  defp colour_literal(atom, _) when is_atom(atom),
    do: Map.has_key?(Scenic.Color.named(), atom)

  defp colour_literal("#" <> _, _), do: true

  defp colour_literal({:{}, _, elems}, _) when length(elems) in [3, 4],
    do: Enum.all?(elems, &is_integer/1)

  defp colour_literal(_, _), do: false

  # ── 2. every character draws ───────────────────────────────────────────────
  #
  # Every string literal under lib/gui, except documentation (`@moduledoc`,
  # `@doc`, `@typedoc`), which is never drawn. Coverage comes from the cmap of
  # the TTF the app ships, not from a list kept by hand.
  #
  # Control characters (`\n`, `\t`, …) are layout, not glyphs, and are skipped.
  # The allow-list: {file, character, why}.
  @glyph_allow_list []

  test "every character in a string under lib/gui is in the app's font" do
    covered = font_coverage(@font_file)

    missing =
      for file <- gui_files(),
          {line, string} <- strings_in(file),
          cp <- String.to_charlist(string),
          cp >= 0x20 and cp != 0x7F,
          not MapSet.member?(covered, cp),
          not Enum.any?(@glyph_allow_list, fn {f, c, _} -> f == file and c == cp end) do
        "  #{file}:#{line}  U+#{cp |> Integer.to_string(16) |> String.pad_leading(4, "0")} " <>
          "#{inspect(<<cp::utf8>>)} in #{inspect(string)}"
      end

    assert missing == [],
           "these characters are not in #{@font_file} and draw as an empty box " <>
             "(draw the mark as a shape, or pick a character the font has):\n" <>
             Enum.join(Enum.uniq(missing), "\n")
  end

  test "the font coverage is read from the TTF and is not trivially full or empty" do
    covered = font_coverage(@font_file)
    # ASCII and the marks the app already uses are in; the ones it learned
    # the hard way are not (AGENTS.md: ⛓ ▸ ● ✕ ⏳ are missing).
    for c <- ~c"Az09 ~↻←×•", do: assert(MapSet.member?(covered, c), <<c::utf8>>)
    for c <- ~c"⛓▸●✕⏳", do: refute(MapSet.member?(covered, c), <<c::utf8>>)
  end

  defp strings_in(file) do
    {:ok, ast} = file |> File.read!() |> Code.string_to_quoted()

    {_, acc} =
      Macro.prewalk(ast, [], fn
        # `Macro.prewalk/3` has no "skip": the doc node is replaced by the
        # atom `:skip`, which has no children, so its string is never visited.
        {:@, _, [{doc, _, _}]}, acc when doc in [:moduledoc, :doc, :typedoc] ->
          {:skip, acc}

        {_, meta, _} = node, acc when is_list(meta) ->
          {node, put_line(acc, meta[:line])}

        string, acc when is_binary(string) ->
          {string, [{current_line(acc), string} | acc]}

        node, acc ->
          {node, acc}
      end)

    for {line, s} <- acc, is_binary(s), do: {line, s}
  end

  defp put_line(acc, nil), do: acc
  defp put_line(acc, line), do: [{:line, line} | acc]

  defp current_line(acc) do
    Enum.find_value(acc, fn
      {:line, l} -> l
      _ -> nil
    end)
  end

  # The set of codepoints the font's cmap maps to a real glyph (not .notdef).
  # Reads the Unicode subtable: format 12 if present, else format 4.
  defp font_coverage(path) do
    font = File.read!(path)
    <<_sfnt::32, num_tables::16, _::binary-size(6), dir::binary>> = font

    tables =
      for <<tag::binary-size(4), _sum::32, offset::32,
            len::32 <- binary_part(dir, 0, num_tables * 16)>>,
          into: %{},
          do: {tag, binary_part(font, offset, len)}

    cmap = Map.fetch!(tables, "cmap")
    <<_version::16, n::16, records::binary>> = cmap

    subtables =
      for <<platform::16, encoding::16, offset::32 <- binary_part(records, 0, n * 8)>> do
        sub = binary_part(cmap, offset, byte_size(cmap) - offset)
        <<format::16, _::binary>> = sub
        {platform, encoding, format, sub}
      end

    case Enum.find(subtables, fn {_, _, f, _} -> f == 12 end) ||
           Enum.find(subtables, fn {p, e, f, _} -> f == 4 and (p == 0 or (p == 3 and e == 1)) end) do
      {_, _, 12, sub} -> format12(sub)
      {_, _, 4, sub} -> format4(sub)
    end
  end

  defp format12(<<12::16, _::16, _len::32, _lang::32, n::32, groups::binary>>) do
    for <<first::32, last::32, glyph::32 <- binary_part(groups, 0, n * 12)>>,
        cp <- first..last,
        glyph + (cp - first) != 0,
        into: MapSet.new(),
        do: cp
  end

  defp format4(<<4::16, _len::16, _lang::16, seg_x2::16, _::binary-size(6), rest::binary>> = sub) do
    seg = div(seg_x2, 2)

    <<ends::binary-size(^seg_x2), _pad::16, starts::binary-size(^seg_x2),
      deltas::binary-size(^seg_x2), _::binary>> = rest

    range_offsets_at = 14 + 3 * seg_x2 + 2
    words = fn bin -> for <<w::16 <- bin>>, do: w end

    [words.(ends), words.(starts), words.(deltas), Enum.to_list(0..(seg - 1))]
    |> Enum.zip()
    |> Enum.flat_map(fn {last, first, delta, i} ->
      ro_pos = range_offsets_at + i * 2
      <<_::binary-size(^ro_pos), range_offset::16, _::binary>> = sub

      for cp <- first..last, cp != 0xFFFF do
        glyph =
          if range_offset == 0 do
            rem(cp + delta, 65536)
          else
            pos = ro_pos + range_offset + 2 * (cp - first)
            <<_::binary-size(^pos), g::16, _::binary>> = sub
            if g == 0, do: 0, else: rem(g + delta, 65536)
          end

        {cp, glyph}
      end
    end)
    |> Enum.reject(fn {_, glyph} -> glyph == 0 end)
    |> MapSet.new(fn {cp, _} -> cp end)
  end

  # ── 3. text contrast ───────────────────────────────────────────────────────
  #
  # Theme declares which text token is drawn on which surface token
  # (`Theme.text_pairs/0`). Each pair's WCAG 2 contrast ratio must reach 4.5.
  # Pairs below it today are pinned at their current ratio (rounded down to
  # two places) so they cannot get worse; raising one is the designer's work
  # and removes its line. The status hues and a card's left bar are marks,
  # not text, and are held to 3:1 (`Theme.mark_pairs/0`), except
  # `cancelled`, which is under 3:1 on purpose and is always drawn with its
  # word.
  @text_floor 4.5
  @mark_floor 3.0

  # Below 4.5 today, pinned at the ratio they have (rounded down), for the
  # designer: design/DESIGN.md "Tokens" raises them.
  # The cursor's and the pointer's card fills (`:cursor`, `:card_hover`) are
  # the lowest: the row Luke reads most.
  @pinned %{
    {:text_muted, :surface} => 4.39,
    {:text_muted, :surface_raised} => 3.94,
    {:text_muted, :card} => 3.02,
    {:text_muted, :card_hover} => 2.46,
    {:text_muted, :cursor} => 2.8,
    {:overdue, :surface} => 3.67,
    {:overdue, :card} => 2.52,
    {:overdue, :card_hover} => 2.06,
    {:overdue, :cursor} => 2.34,
    {:accent, :card} => 3.13,
    {:accent, :card_hover} => 2.55,
    {:accent, :cursor} => 2.91,
    {:success, :card} => 3.51,
    {:success, :card_hover} => 2.86,
    {:success, :cursor} => 3.26,
    {:error, :panel} => 4.41,
    {:chip_text, {:priority, nil}} => 3.63
  }
  @mark_pinned %{
    # Drawn with its word, always (design/DESIGN.md "Tokens"): receding is the point.
    {{:status, "cancelled"}, :surface} => 2.11,
    {{:status, "cancelled"}, :surface_raised} => 1.9,
    {{:status, "cancelled"}, :card} => 1.45,
    {{:status, "cancelled"}, :card_hover} => 1.18,
    {{:status, "cancelled"}, :cursor} => 1.35,
    # Below 3:1 today, pinned for the designer: untriaged's grey on the
    # board's column header and on a card, and every hue but done's on the
    # cursor's or the pointer's card (done misses on the pointer's only).
    {{:status, nil}, :surface_raised} => 2.74,
    {{:status, nil}, :card} => 2.1,
    {{:status, nil}, :card_hover} => 1.71,
    {{:status, nil}, :cursor} => 1.94,
    {{:status, "in_progress"}, :card_hover} => 2.55,
    {{:status, "in_progress"}, :cursor} => 2.91,
    {{:status, "blocked"}, :card_hover} => 2.62,
    {{:status, "blocked"}, :cursor} => 2.99,
    {{:status, "done"}, :card_hover} => 2.86,
    # A card's left bar: the cursor's accent, and overdue on a card that is
    # not the cursor.
    {:accent, :cursor} => 2.91,
    {:overdue, :card} => 2.52,
    {:overdue, :card_hover} => 2.06
  }

  test "every text token reaches 4.5:1 on the surfaces Theme puts it on" do
    check_pairs(Theme.text_pairs(), @text_floor, @pinned)
  end

  test "every mark reaches 3:1 on the surfaces Theme puts it on" do
    check_pairs(Theme.mark_pairs(), @mark_floor, @mark_pinned)
  end

  test "the contrast formula matches WCAG's own examples" do
    assert_in_delta ratio({0, 0, 0}, {255, 255, 255}), 21.0, 0.001
    assert_in_delta ratio({255, 255, 255}, {255, 255, 255}), 1.0, 0.001
    # #777 on white is WCAG's classic near-miss: 4.48.
    assert_in_delta ratio({119, 119, 119}, {255, 255, 255}), 4.48, 0.01
  end

  defp check_pairs(pairs, floor, pinned) do
    results =
      for {fg, bg} <- pairs do
        r = ratio(rgb(fg), rgb(bg))
        {{fg, bg}, r, Map.get(pinned, {fg, bg}, floor)}
      end

    failing = for {pair, r, min} <- results, r < min, do: {pair, Float.round(r, 2), min}

    assert failing == [],
           "contrast below the floor ({fg, bg}, ratio, required):\n" <>
             Enum.map_join(failing, "\n", &("  " <> inspect(&1)))

    for {pair, _min} <- pinned do
      assert pair in pairs, "pinned pair #{inspect(pair)} is not declared by Theme: remove it"
      {_, r, _} = Enum.find(results, fn {p, _, _} -> p == pair end)

      assert r < floor,
             "#{inspect(pair)} now reaches #{Float.round(r, 2)}: unpin it (remove its line)"
    end
  end

  defp rgb(token) do
    case Theme.pair_color(token) do
      {r, g, b} -> {r, g, b}
      {r, g, b, _a} -> {r, g, b}
      atom when is_atom(atom) -> atom |> Scenic.Color.to_rgb() |> elem(1)
    end
  end

  defp ratio(a, b) do
    {hi, lo} =
      Enum.min_max_by([luminance(a), luminance(b)], & &1) |> then(fn {l, h} -> {h, l} end)

    (hi + 0.05) / (lo + 0.05)
  end

  defp luminance({r, g, b}) do
    [r, g, b]
    |> Enum.map(fn c ->
      s = c / 255
      if s <= 0.03928, do: s / 12.92, else: :math.pow((s + 0.055) / 1.055, 2.4)
    end)
    |> then(fn [r, g, b] -> 0.2126 * r + 0.7152 * g + 0.0722 * b end)
  end

  # ── helpers ────────────────────────────────────────────────────────────────

  defp gui_files, do: @gui_glob |> Path.wildcard() |> Enum.sort()
end
