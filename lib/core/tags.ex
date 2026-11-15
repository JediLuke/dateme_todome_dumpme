defmodule TodoMe.Core.Tags do
  @moduledoc """
  The user's labels versus the tags a TODO carries for the machine.

  A TODO's tag list mixes the user's labels with the `#TODO` marker (Memelex
  adds it) and ISO-8601 date tags (the constellation's loose date spelling,
  see `TodoMe.Memex.TODOs`). A date is not a label. Only labels are shown as
  chips, offered as suggestions, or edited; the rest survive every edit.
  """

  alias TodoMe.Core.Sort

  @markers ["#TODO", "TODO", "#todo", "todo"]
  @iso_date ~r/^\d{4}-\d{2}-\d{2}$/

  def user_tag?(tag) when is_binary(tag),
    do: tag not in @markers and not Regex.match?(@iso_date, tag)

  def user_tag?(_tag), do: false

  @doc "One of the four spellings of the TODO marker every TODO carries."
  def marker?(tag), do: tag in @markers

  def user_tags(tags), do: tags |> List.wrap() |> Enum.filter(&user_tag?/1)

  @doc """
  Every label on these TODOs, once, in the title sort's order: case folded
  and accents with their plain letter (QA Q-043). Spelling is untouched.
  """
  def vocabulary(todos) do
    todos
    |> Enum.flat_map(&user_tags(&1.tags))
    |> Enum.uniq()
    |> Enum.sort_by(&Sort.text_key/1)
  end

  @doc """
  The tags the details editor shows as chips: the labels and every ISO day,
  the Due or Planned day's own included (the user, QA Q-028). Removing a
  day's chip leaves the date itself alone. Only the marker stays hidden.
  """
  def editor_tags(tags), do: tags |> List.wrap() |> Enum.filter(&editor_tag?/1)

  defp editor_tag?(tag), do: is_binary(tag) and not marker?(tag)

  @doc """
  Labels as stored: trimmed, blanks and exact repeats dropped. Spelling and
  case stay as typed (QA Q-004), and a label can't be a system tag.
  """
  def normalize(labels), do: clean(labels, &user_tag?/1)

  defp clean(labels, keep?) do
    labels
    |> List.wrap()
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.trim/1)
    |> Enum.filter(&(keep?.(&1) and &1 != ""))
    |> Enum.uniq()
  end

  @doc """
  The editor tags to save from an editor opened on `base` and left at
  `edited`, when the TODO's editor tags are `current` by then: what the user
  removed goes, what they added comes, and whatever another client changed
  meanwhile stays changed (QA B-127).
  """
  def merge_edit(current, base, edited) do
    removed = base -- edited
    added = edited -- base

    (clean(current, &editor_tag?/1) -- removed)
    |> Kernel.++(added)
    |> clean(&editor_tag?/1)
  end

  @doc "A TODO's full tag list with its editor tags replaced by `chips`."
  def replace_editor_tags(tags, chips) do
    tags
    |> List.wrap()
    |> Enum.reject(&editor_tag?/1)
    |> Kernel.++(clean(chips, &editor_tag?/1))
    |> Enum.uniq()
  end

  @doc "A TODO's full tag list with its labels replaced by `labels`."
  def replace_user_tags(tags, labels) do
    tags
    |> List.wrap()
    |> Enum.reject(&user_tag?/1)
    |> Kernel.++(normalize(labels))
    |> Enum.uniq()
  end
end
