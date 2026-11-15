defmodule TodoMe.GUI.Clipboard do
  @moduledoc """
  The clipboard every contrib text field copies to and pastes from
  (`config :scenic_widget_contrib, :clipboard_adapter`): contrib's own
  System adapter, with the paste made valid UTF-8.

  `xclip -o` hands back whatever bytes the clipboard holds, and a TextField
  inserts them as they are: a Latin-1 `é` from a legacy app, or any stray
  byte, killed the field on its next render, and the New TODO title then
  took nothing until the app restarted (QA B-445). Each run of bytes that
  isn't UTF-8 is read as Latin-1, as most editors fall back to, so
  `caf\\xE9` pastes as `café`. (U+FFFD would draw as a box: the UI font has
  no glyph for it.) Control characters are left to each host's cleaner.
  """

  @behaviour ScenicWidgets.Clipboard

  alias ScenicWidgets.Clipboard.System, as: SystemClipboard
  alias TodoMe.Core.Validate

  @impl true
  def copy(text), do: SystemClipboard.copy(text)

  @impl true
  def paste do
    case SystemClipboard.paste() do
      {:ok, text} -> {:ok, Validate.valid_utf8(text)}
      error -> error
    end
  end
end
