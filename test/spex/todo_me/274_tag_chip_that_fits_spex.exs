defmodule TodoMe.TagChipThatFitsSpex do
  @moduledoc """
  A chosen tag chip draws a label exactly as wide as its room whole, not
  the label less its last letter and a "…".

  From QA B-384 (shift 20261018-053001): `TagEditor.fit/3` called
  `FontMetrics.shorten/5` directly, which keeps room for its "…" even
  when the text fits.

  Black-box, as spex 267 and 273: a 300-character label typed into the
  New TODO dialog's Tags shows how many glyphs a chip has room for (the
  cut keeps all it can); a second label of exactly that many glyphs must
  then be drawn whole on its own chip.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @prefix "fit probe "

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp probe(length, fill),
    do: @prefix <> String.duplicate(fill, length - String.length(@prefix))

  # The labels drawn on chips (each run is "<label> x"), probe ones only.
  defp chips do
    ScenicMcp.Query.rendered_text_list()
    |> Enum.filter(&(String.starts_with?(&1, @prefix) and String.ends_with?(&1, " x")))
    |> Enum.map(&String.replace_suffix(&1, " x", ""))
  end

  defp wait_for_chip(pred) do
    Enum.find_value(1..30, fn _try ->
      Enum.find(chips(), pred) || (Process.sleep(100) && nil)
    end)
  end

  defp add_tag!(label) do
    Process.sleep(200)
    Keyboard.type(label)
    Process.sleep(300)
    Keyboard.chord(:key_enter)
  end

  spex "A tag chip exactly as wide as its room is drawn whole",
    description: "a chosen label that fits keeps its last letter",
    tags: [:create, :tags] do
    scenario "a label of exactly a chip's room, beside a cut one" do
      given_ "the New TODO dialog with a 300-character label chosen", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        AppReset.focus_field!(:tag_field)
        add_tag!(probe(300, "x"))
        cut = wait_for_chip(&String.ends_with?(&1, "…"))
        assert cut, "no chip drew the long label cut: #{inspect(chips())}"
        {:ok, Map.put(context, :room, String.length(cut))}
      end

      when_ "a label of exactly that many glyphs is chosen too", context do
        label = probe(context.room, "y")
        add_tag!(label)
        wait_for_chip(&(&1 == label))
        {:ok, Map.put(context, :label, label)}
      end

      then_ "its chip draws all of it", context do
        drawn = Enum.filter(chips(), &String.contains?(&1, "y"))

        assert drawn == [context.label],
               "a #{context.room}-glyph label that fits was cut: #{inspect(drawn)}"

        Keyboard.chord(:key_esc)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
