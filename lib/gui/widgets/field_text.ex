defmodule TodoMe.GUI.Widgets.FieldText do
  @moduledoc """
  What a host's child `ScenicWidgets.TextField` holds right now.

  Contrib answers Ctrl+X with `{:clipboard_cut, id, cut_text}` alone, never
  a `:text_changed`, so a host that keeps a draft from `:text_changed` kept
  the cut text: an emptied title still created the old one (QA B-114). The
  host reads what the cut left instead. The field sends the event before it
  finishes the cut and answers this fetch only after, so the text is current.
  """

  alias ScenicWidgets.TextField.State

  @spec of(Scenic.Scene.t(), term()) :: String.t() | nil
  def of(scene, id) do
    case Scenic.Scene.fetch_child(scene, id) do
      {:ok, [%State{} = state | _]} -> State.get_text(state)
      _other -> nil
    end
  end

  @doc """
  What a field must be rebuilt with to look and type as it does now: its
  text, caret and keyboard as the field's init options, or `%{}` if there is
  no such field. A host whose resize re-inits its fields keeps the typing
  with these (QA B-203).
  """
  @spec live(Scenic.Scene.t(), term()) :: map()
  def live(scene, id) do
    case Scenic.Scene.fetch_child(scene, id) do
      {:ok, [%State{} = state | _]} ->
        %{
          initial_text: State.get_text(state),
          initial_cursor: state.cursor,
          focused: state.focused
        }

      _other ->
        %{}
    end
  end

  @doc """
  Sets the child field's text with its caret at the end, scrolled into view.
  Contrib's text put moves the caret but not the scroll, so a field that
  held a longer text went on showing the old stretch, its caret out of view
  until the next key (QA B-250). The caret move that follows scrolls to it.
  """
  @spec put(Scenic.Scene.t(), term(), String.t()) :: :ok
  def put(scene, id, text) when is_binary(text) do
    lines = String.split(text, "\n")
    caret = {length(lines), String.length(List.last(lines)) + 1}
    Scenic.Scene.put_child(scene, id, text)
    Scenic.Scene.put_child(scene, id, {:action, {:set_cursor, caret}})
    :ok
  end

  @doc """
  Cleans what the child field reported (`raw`) with `clean_fun` and, if
  that changed it, puts the clean text back with the caret where the paste
  left it, less whatever the cleaning took out before it. `put/3` moves the
  caret to the end, so a paste the host cleaned in the middle of a title
  sent the next letter to the title's end (QA B-448; the description's own,
  B-442). Returns the clean text.
  """
  @spec put_cleaned(Scenic.Scene.t(), term(), String.t(), (String.t() -> String.t())) ::
          String.t()
  def put_cleaned(scene, id, raw, clean_fun) do
    clean = clean_fun.(raw)

    if clean != raw do
      caret = caret(scene, id)
      Scenic.Scene.put_child(scene, id, clean)

      if caret do
        Scenic.Scene.put_child(
          scene,
          id,
          {:action, {:set_cursor, cleaned_caret(clean_fun, raw, caret)}}
        )
      end
    end

    clean
  end

  # The caret's place in the clean text: the text before it, cleaned alike.
  defp cleaned_caret(clean_fun, text, {line, col}) do
    lines = String.split(text, "\n")

    if line in 1..length(lines)//1 do
      {before, [current | _]} = Enum.split(lines, line - 1)
      prefix = Enum.join(before ++ [String.slice(current, 0, max(col - 1, 0))], "\n")
      clean_lines = prefix |> clean_fun.() |> String.split("\n")
      {length(clean_lines), max(String.length(List.last(clean_lines)) + 1, 1)}
    else
      {line, col}
    end
  end

  @doc """
  Where the child field's caret is, `{line, column}` (1-based), or nil. No
  event carries it, so the description editor's `[[` picker asks on each
  `:text_changed` (QA B-075 piece 3).
  """
  @spec caret(Scenic.Scene.t(), term()) :: {pos_integer(), pos_integer()} | nil
  def caret(scene, id) do
    case Scenic.Scene.fetch_child(scene, id) do
      {:ok, [%State{cursor: {_line, _col} = cursor} | _]} -> cursor
      _other -> nil
    end
  end
end
