defmodule TodoMe.Core.Validate do
  @moduledoc "Validation at GUI choreography boundaries."

  def new_todo_form(%{title: title}) when is_binary(title) do
    if blank?(title), do: {:error, "Title is required"}, else: :ok
  end

  @doc """
  Nothing a reader could see: whitespace, or only format characters such as
  a zero-width space, a direction mark or a BOM, which `String.trim/1` keeps
  (QA B-226).
  """
  def blank?(text) when is_binary(text), do: Regex.match?(~r/^[\s\p{Cf}]*$/u, text)

  @doc """
  A title as stored: one line, trimmed. A newline pasted into the one-line
  title field becomes a space, with the whitespace around it (QA B-071).
  """
  def title(title) when is_binary(title) do
    trimmed = title |> one_line() |> String.trim()
    if blank?(trimmed), do: "", else: trimmed
  end

  @doc """
  Text from a one-line field: a pasted newline, with the whitespace around
  it, becomes one space. Not trimmed, so a space typed at the end of a search
  survives (QA B-112).
  """
  def one_line(text) when is_binary(text), do: String.replace(text, ~r/\s*\R\s*/u, " ")

  @doc """
  Pasted text as a field can keep it: any line break (`\\r\\n`, a lone
  `\\r`, a vertical tab, a form feed, U+0085, U+2028, U+2029) becomes
  `\\n`, and every other control character but a tab goes. Kept, each view
  drew them as boxes, and a `\\r` drew a description's lines over each
  other (QA B-443). A zero-width space, a word joiner and a BOM go too: none
  has a form or changes the text around it here, each drew a box, and one
  inside a word hid it from search (QA B-449).
  """
  def printable(text) when is_binary(text) do
    text
    |> String.replace(~r/\R/u, "\n")
    |> String.replace(~r/[\x00-\x08\x0B-\x1F\x7F\x{80}-\x{9F}\x{200B}\x{2060}\x{FEFF}]/u, "")
  end

  @doc """
  `text` as a string: each run of bytes that isn't UTF-8 read as Latin-1,
  as most editors fall back to, so `caf\\xE9` is `café`. Bytes like that
  from the clipboard (QA B-445) or written into the memex by another
  program (QA B-446) killed whatever measured or drew them. (U+FFFD would
  draw as a box: the UI font has no glyph for it.)
  """
  def valid_utf8(text) when is_binary(text) do
    if String.valid?(text) do
      text
    else
      text
      |> String.chunk(:valid)
      |> Enum.map_join(fn chunk ->
        if String.valid?(chunk), do: chunk, else: :unicode.characters_to_binary(chunk, :latin1)
      end)
    end
  end
end
