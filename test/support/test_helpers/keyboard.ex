defmodule TodoMe.TestHelpers.Keyboard do
  @moduledoc """
  Types the way a real keyboard does: a key press, then the codepoint, then a
  key release, with Shift held for capitals and shifted symbols.

  `ScenicMcp.Probes.send_text/1` sends bare codepoints, so a spex typing with
  it can never see a text field and a global shortcut both acting on one
  keystroke — which is how typing `?` into a title opened Help (QA B-002).
  The sequence copies `qa/lib/qa_driver.exs`. Only the US-layout characters a
  spex needs are mapped; anything else is a loud error, not a silent codepoint.
  """

  alias ScenicMcp.Tools

  @key_gap_ms 12

  @punct %{
    " " => {:key_space, []},
    "?" => {:key_slash, [:shift]},
    "/" => {:key_slash, []},
    "<" => {:key_comma, [:shift]},
    ">" => {:key_dot, [:shift]},
    "," => {:key_comma, []},
    "." => {:key_dot, []},
    "&" => {:key_7, [:shift]},
    "(" => {:key_9, [:shift]},
    ")" => {:key_0, [:shift]},
    "\"" => {:key_apostrophe, [:shift]},
    "\\" => {:key_backslash, []},
    ";" => {:key_semicolon, []},
    ":" => {:key_semicolon, [:shift]},
    "_" => {:key_minus, [:shift]},
    "-" => {:key_minus, []},
    "[" => {:key_leftbrace, []},
    "]" => {:key_rightbrace, []},
    "{" => {:key_leftbrace, [:shift]},
    "}" => {:key_rightbrace, [:shift]}
  }

  @doc "Types `text` one real keystroke at a time."
  def type(text) when is_binary(text) do
    text |> String.graphemes() |> Enum.each(&stroke/1)
    :ok
  end

  @doc """
  Sends `text` the way an emoji picker, IME or compose key does through
  the real driver: one `:codepoint` event per codepoint, with no key event,
  so "👍🏽" arrives as 👍 then 🏽 (`scenic_driver_local` converts each
  GLFW char callback alone). `type/1` sends a grapheme whole.
  """
  def compose(text) when is_binary(text) do
    text
    |> String.codepoints()
    |> Enum.each(fn cp ->
      send!({:codepoint, {cp, []}})
      Process.sleep(@key_gap_ms)
    end)
  end

  @doc """
  Presses a non-printing key, e.g. `chord(:key_s, [:ctrl])`. The modifier
  keys go down first and come up last, as on a real keyboard: a widget that
  tracks Ctrl from its own key events never sees a chord without them.
  """
  def chord(key, mods \\ []) when is_atom(key) do
    Enum.each(mods, &send!({:key, {modifier_key(&1), 1, []}}))
    send!({:key, {key, 1, mods}})
    Process.sleep(@key_gap_ms)
    send!({:key, {key, 0, mods}})
    Enum.each(mods, &send!({:key, {modifier_key(&1), 0, []}}))
    :ok
  end

  @doc """
  Puts a key down, or lets it up, on its own: holding Shift through a wheel
  turn is two events with the wheel between them.
  """
  def down(key, mods \\ []) when is_atom(key), do: send!({:key, {key, 1, mods}})
  def up(key, mods \\ []) when is_atom(key), do: send!({:key, {key, 0, mods}})

  defp modifier_key(:shift), do: :key_leftshift
  defp modifier_key(:ctrl), do: :key_leftctrl
  defp modifier_key(:alt), do: :key_leftalt

  @doc """
  Holds a key down long enough for the OS to auto-repeat it `repeats` times:
  one press, then a repeat (value 2) per tick, each with its codepoint as
  GLFW sends them, then the release.
  """
  def hold(grapheme_or_key, repeats, tick_ms \\ 35)

  def hold(key, repeats, tick_ms) when is_atom(key), do: hold({key, [], nil}, repeats, tick_ms)

  def hold(grapheme, repeats, tick_ms) when is_binary(grapheme) do
    {key, mods} = key_for(grapheme)
    hold({key, mods, grapheme}, repeats, tick_ms)
  end

  def hold({key, mods, codepoint}, repeats, tick_ms) do
    send!({:key, {key, 1, mods}})
    if codepoint, do: send!({:codepoint, {codepoint, mods}})

    for _ <- 1..repeats//1 do
      Process.sleep(tick_ms)
      send!({:key, {key, 2, mods}})
      if codepoint, do: send!({:codepoint, {codepoint, mods}})
    end

    Process.sleep(@key_gap_ms)
    send!({:key, {key, 0, mods}})
    :ok
  end

  defp stroke(grapheme) do
    {key, mods} = key_for(grapheme)
    Enum.each(mods, fn _ -> send!({:key, {:key_leftshift, 1, []}}) end)
    send!({:key, {key, 1, mods}})
    send!({:codepoint, {grapheme, mods}})
    Process.sleep(@key_gap_ms)
    send!({:key, {key, 0, mods}})
    Enum.each(mods, fn _ -> send!({:key, {:key_leftshift, 0, mods}}) end)
    Process.sleep(@key_gap_ms)
  end

  defp key_for(<<c>> = g) when c in ?a..?z, do: {String.to_atom("key_" <> g), []}

  defp key_for(<<c>> = g) when c in ?A..?Z,
    do: {String.to_atom("key_" <> String.downcase(g)), [:shift]}

  defp key_for(<<c>> = g) when c in ?0..?9, do: {String.to_atom("key_" <> g), []}

  defp key_for(g),
    do: Map.get(@punct, g) || raise(ArgumentError, "no US key mapped for #{inspect(g)}")

  defp send!(event) do
    case Tools.send_input(event) do
      {:ok, _} -> :ok
      other -> raise "send_input #{inspect(event)} failed: #{inspect(other)}"
    end
  end
end
