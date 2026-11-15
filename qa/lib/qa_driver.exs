# QaDriver — compiled into the running QA node by `qa/bin/qa`, never into
# the application. It lives outside `elixirc_paths`, so the boundary compiler
# never sees it and it can reach anything a tester needs.
#
# The one rule it exists to keep: input arrives the way a real keyboard and
# mouse deliver it. GLFW reports a printable key as a key press, then a
# codepoint, then a key release — with Shift held for capitals and shifted
# symbols, and with no codepoint at all for Ctrl/Alt chords. scenic_mcp's
# `send_text` sends bare codepoints, which hides every bug where a text field
# and a global shortcut both see the same keystroke.
defmodule QaDriver do
  alias ScenicMcp.Tools

  @key_gap_ms 12

  # ── keyboard ──────────────────────────────────────────────────────────────

  @doc "Type text like a person at a US keyboard. `\\n` is Enter, `\\t` is Tab."
  def type(text) when is_binary(text) do
    text |> String.graphemes() |> Enum.each(&type_grapheme/1)
    :ok
  end

  @doc """
  Press one key or chord: "esc", "enter", "tab", "shift+tab", "ctrl+v",
  "ctrl+shift+z", "?", "n", "f1", "page_down". A printable key without
  Ctrl/Alt also delivers its codepoint, as a real keyboard does.
  """
  def key(spec) when is_binary(spec) do
    {mods, name} = parse_chord(spec)

    case char_key(name) do
      {atom, char_mods, char} ->
        mods = Enum.uniq(mods ++ char_mods)
        codepoint = if Enum.any?(mods, &(&1 in [:ctrl, :alt])), do: nil, else: char
        stroke(atom, mods, codepoint)

      nil ->
        stroke(named_key!(name), mods, nil)
    end

    :ok
  end

  @doc "Send a raw Scenic input event, e.g. {:key, {:key_slash, 1, [:shift]}}."
  def raw(event), do: send_input(event)

  defp type_grapheme("\n"), do: stroke(:key_enter, [], nil)
  defp type_grapheme("\t"), do: stroke(:key_tab, [], nil)

  defp type_grapheme(g) do
    case char_key(g) do
      {atom, mods, char} -> stroke(atom, mods, char)
      # Anything off the US layout (accents, emoji, CJK) arrives the way an
      # IME or compose key delivers it: a codepoint with no key event.
      nil -> send_input({:codepoint, {g, []}})
    end

    Process.sleep(@key_gap_ms)
  end

  defp stroke(atom, mods, codepoint) do
    Enum.each(mods, &send_input({:key, {modifier_key(&1), 1, []}}))
    send_input({:key, {atom, 1, mods}})
    if codepoint, do: send_input({:codepoint, {codepoint, mods}})
    Process.sleep(@key_gap_ms)
    send_input({:key, {atom, 0, mods}})
    Enum.each(Enum.reverse(mods), &send_input({:key, {modifier_key(&1), 0, mods}}))
  end

  defp modifier_key(:shift), do: :key_leftshift
  defp modifier_key(:ctrl), do: :key_leftctrl
  defp modifier_key(:alt), do: :key_leftalt

  defp parse_chord(spec) do
    parts = String.split(spec, "+")
    # "ctrl++" and "+" mean the plus key itself.
    {mod_parts, [name]} =
      case parts do
        [""] -> {[], ["+"]}
        _ -> if List.last(parts) == "", do: {Enum.drop(parts, -2), ["+"]}, else: Enum.split(parts, -1)
      end

    mods =
      Enum.map(mod_parts, fn m ->
        case String.downcase(m) do
          "shift" -> :shift
          c when c in ["ctrl", "control"] -> :ctrl
          "alt" -> :alt
          other -> raise ArgumentError, "unknown modifier #{inspect(other)}"
        end
      end)

    {mods, name}
  end

  @named %{
    "esc" => :key_esc, "escape" => :key_esc, "enter" => :key_enter, "return" => :key_enter,
    "tab" => :key_tab, "backspace" => :key_backspace, "bs" => :key_backspace,
    "delete" => :key_delete, "del" => :key_delete, "insert" => :key_insert,
    "up" => :key_up, "down" => :key_down, "left" => :key_left, "right" => :key_right,
    "home" => :key_home, "end" => :key_end, "space" => :key_space,
    "page_up" => :key_pageup, "pageup" => :key_pageup, "pgup" => :key_pageup,
    "page_down" => :key_pagedown, "pagedown" => :key_pagedown, "pgdn" => :key_pagedown
  }

  defp named_key!("space"), do: :key_space

  defp named_key!(name) do
    down = String.downcase(name)

    cond do
      Map.has_key?(@named, down) -> @named[down]
      Regex.match?(~r/^f([1-9]|1[0-2])$/, down) -> String.to_atom("key_" <> down)
      String.starts_with?(down, "key_") -> String.to_existing_atom(down)
      true -> raise ArgumentError, "unknown key #{inspect(name)}"
    end
  end

  @shifted_digits %{")" => "0", "!" => "1", "@" => "2", "#" => "3", "$" => "4",
                    "%" => "5", "^" => "6", "&" => "7", "*" => "8", "(" => "9"}
  @punct %{
    " " => {:key_space, false}, "-" => {:key_minus, false}, "_" => {:key_minus, true},
    "=" => {:key_equal, false}, "+" => {:key_equal, true},
    "[" => {:key_leftbrace, false}, "{" => {:key_leftbrace, true},
    "]" => {:key_rightbrace, false}, "}" => {:key_rightbrace, true},
    "\\" => {:key_backslash, false}, "|" => {:key_backslash, true},
    ";" => {:key_semicolon, false}, ":" => {:key_semicolon, true},
    "'" => {:key_apostrophe, false}, "\"" => {:key_apostrophe, true},
    "," => {:key_comma, false}, "<" => {:key_comma, true},
    "." => {:key_dot, false}, ">" => {:key_dot, true},
    "/" => {:key_slash, false}, "?" => {:key_slash, true},
    "`" => {:key_grave, false}, "~" => {:key_grave, true}
  }

  # {key atom, modifiers the layout adds, codepoint} for a printable US key.
  defp char_key(<<c>> = g) when c in ?a..?z, do: {String.to_atom("key_" <> g), [], g}
  defp char_key(<<c>> = g) when c in ?A..?Z,
    do: {String.to_atom("key_" <> String.downcase(g)), [:shift], g}
  defp char_key(<<c>> = g) when c in ?0..?9, do: {String.to_atom("key_" <> g), [], g}

  defp char_key(g) do
    cond do
      d = @shifted_digits[g] -> {String.to_atom("key_" <> d), [:shift], g}
      p = @punct[g] -> {elem(p, 0), if(elem(p, 1), do: [:shift], else: []), g}
      true -> nil
    end
  end

  # ── mouse ─────────────────────────────────────────────────────────────────

  def click(x, y, button \\ "left"),
    do: ok!(Tools.handle_mouse_click(%{"x" => x, "y" => y, "button" => button}))

  def double_click(x, y) do
    click(x, y)
    Process.sleep(60)
    click(x, y)
  end

  def move(x, y), do: ok!(Tools.handle_mouse_move(%{"x" => x, "y" => y}))

  def drag(x1, y1, x2, y2, steps \\ 12) do
    move(x1, y1)
    ok!(Tools.handle_mouse_down(%{"x" => x1, "y" => y1}))

    for i <- 1..steps do
      move(x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps)
      Process.sleep(16)
    end

    ok!(Tools.handle_mouse_up(%{"x" => x2, "y" => y2}))
  end

  def scroll(dx, dy, x, y), do: ok!(Tools.handle_scroll(%{"dx" => dx, "dy" => dy, "x" => x, "y" => y}))

  # ── observation ───────────────────────────────────────────────────────────

  @doc "The TodoStore snapshot as a table, in visible order."
  def todos do
    s = Scenic.PubSub.get(:radix_todos)

    IO.puts(
      "filter=#{inspect(s.filter)} sort=#{inspect(s.sort)} search=#{inspect(s.search)} " <>
        "cursor=#{inspect(s.cursor)} today=#{s.today} rev=#{s.revision} " <>
        "visible=#{length(s.visible)}/#{length(s.all)} last_error=#{inspect(s.last_error)}"
    )

    s.visible
    |> Enum.with_index(1)
    |> Enum.each(fn {t, i} ->
      meta = t.meta |> List.wrap() |> Enum.reduce(%{}, &Map.merge(&2, &1 || %{}))
      tags = Enum.reject(t.tags || [], &(&1 == "#TODO"))

      IO.puts(
        String.pad_leading("#{i}", 3) <>
          "  #{String.slice(t.uuid, 0, 8)}  #{inspect(t.title)}  status=#{t.status || "-"}" <>
          "  #{Enum.map_join(meta, " ", fn {k, v} -> "#{k}=#{inspect(v)}" end)}" <>
          if(tags == [], do: "", else: "  tags=#{inspect(tags)}") <>
          "  data=#{inspect(String.slice(to_string(t.data), 0, 40))}"
      )
    end)
  end

  def view do
    IO.inspect(Scenic.PubSub.get(:radix_todo_view), pretty: true, limit: :infinity)
    :ok
  end

  def clickables do
    case Tools.find_clickable_elements(%{}) do
      {:ok, %{elements: els}} ->
        Enum.each(els, fn e -> IO.puts("#{inspect(e[:id] || e["id"])}  #{inspect(e[:center] || e["center"])}") end)

      other ->
        IO.inspect(other, pretty: true, limit: 60)
    end
  end

  def text, do: ScenicMcp.Query.rendered_text_list() |> Enum.each(&IO.puts/1)

  # ── state ─────────────────────────────────────────────────────────────────

  def reset, do: TodoMe.TestHelpers.AppReset.reset!()
  def bulk(n), do: TodoMe.TestHelpers.MemexSeeder.reset_with_bulk!(n)
  def untriaged(n), do: TodoMe.TestHelpers.MemexSeeder.reset_with_untriaged!(n)
  def resize(w, h), do: TodoMe.TestHelpers.ViewportResizer.resize(w, h)

  # ── plumbing ──────────────────────────────────────────────────────────────

  defp send_input(event), do: ok!(Tools.send_input(event))

  defp ok!({:ok, _}), do: :ok
  defp ok!(:ok), do: :ok
  defp ok!(other), do: raise("input failed: #{inspect(other)}")
end
