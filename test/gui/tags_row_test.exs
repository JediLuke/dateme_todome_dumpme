defmodule TodoMe.GUI.Widgets.TagsRowTest do
  @moduledoc """
  The tag chips on a list row, a board card and the details pane.

  From QA B-241: a label cut to fit at a space read "deep …", a gap before
  the "…" that reads as a missing word.
  """
  use ExUnit.Case, async: true

  alias Scenic.Graph
  alias TodoMe.GUI.Widgets.TagsRow

  defp chip_texts(tags, max_width) do
    graph = TagsRow.draw(Graph.build(), %{tags: tags, at: {0, 0}, max_width: max_width})

    for {_uid, %{module: Scenic.Primitive.Text, data: text}} <- graph.primitives, do: text
  end

  test "a label cut at a space has no gap before its …" do
    label = "deep work on the quarterly report"

    for width <- 30..300 do
      for text <- chip_texts([label], width) do
        refute text =~ ~r/\s…$/u, "a #{width} px row reads #{inspect(text)}"
      end
    end
  end

  test "a label that fits is drawn whole" do
    assert chip_texts(["deep work"], 300) == ["deep work"]
  end
end
