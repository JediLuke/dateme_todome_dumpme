defmodule TodoMe.HistoryRenameKeepsItsQuoteSpex do
  @moduledoc """
  A History line that already fits is drawn as it is: a rename to a very
  long title ends in its shortened name and the closing quote.

  From QA B-383 (shift 20261018-030001): at 1000×1000, renaming "Water
  the plants" to a 164-character word drew `to "Superca……`, two "…" and no
  closing quote. The line had been fitted to 454 of its 460 px, but
  `FontMetrics.shorten/5` keeps room for its own "…" and cut it again.
  Renamed by mouse in the editor with real keys; asserted on the drawn
  text runs.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Water the plants"
  @long String.slice(String.duplicate("Supercalifragilistic", 9), 0, 164)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp rename_runs,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Renamed"))

  spex "A History rename line keeps its closing quote",
    description: "a line that fits is not cut again",
    tags: [:details, :history, :resize] do
    scenario "\"#{@title}\" renamed to a 164-character word at 1000×1000" do
      given_ "\"#{@title}\" open in a 1000×1000 window", context do
        AppReset.reset!()
        ViewportResizer.resize(1000, 1000)
        Process.sleep(800)
        assert AppReset.wait_for_text?(@title)
        Process.sleep(300)
        AppReset.click_todo!(@title)
        uuid = AppReset.todo!(@title).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Edit is pressed, the title replaced and Save pressed", context do
        assert AppReset.wait_for_on_screen?([:edit_todo])
        AppReset.click_element_at!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        Process.sleep(300)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type(@long)
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(
                 &Enum.any?(&1.all, fn t -> t.uuid == context.uuid and t.title == @long end)
               ),
               "the rename was not saved"

        {:ok, context}
      end

      then_ "History's rename line ends in one \"…\" and the closing quote", context do
        assert AppReset.wait_for_text_matching?(
                 ~r/^.*Renamed from "#{@title}" to "Super[a-z]*…"$/u
               ),
               "the rename line was cut again: #{inspect(rename_runs())}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
