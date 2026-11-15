defmodule TodoMe.DeepTreeNoteSpex do
  @moduledoc """
  The tree draws ten levels. The tenth, which still has subtasks, has no
  caret but a "N more levels" note; a press on the note opens that TODO in
  the details pane, which lists the next level, and the note stays whole
  beside the pane.

  From QA B-204: with the pane open the note read "2 more leve…" on a row
  with nothing else on its second line: it kept clear of the tag chips'
  band though the row had no tags to draw.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @root "Old idea"
  @deep Enum.map(1..11, &"Deep level #{String.pad_leading(Integer.to_string(&1), 2, "0")}")
  @tenth Enum.at(@deep, 8)
  @eleventh Enum.at(@deep, 9)
  @note "2 more levels"
  # The note's centre on its row in a 1680-px list with no pane: right-aligned
  # left of the "0/1" pill's column, on the row's second line.
  @note_x 1560
  @note_dy 18

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Deep tree note",
    description: "the tenth level's note opens it and stays whole beside the pane",
    tags: [:subtasks, :list] do
    scenario "pressing \"2 more levels\" opens that TODO; the note is not cut" do
      given_ "a chain eleven subtasks deep under one TODO, drawn open", context do
        AppReset.reset!()
        AppReset.reset_view!()

        # Setup, not the gesture under test: spex 29 drives the subtask field.
        # A new subtask opens every row above it, so the chain is drawn open.
        Enum.reduce(@deep, AppReset.todo!(@root).uuid, fn title, parent ->
          TodoStore.add_subtask(parent, title)
          assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end))
          AppReset.todo!(title).uuid
        end)

        assert AppReset.wait_for_todos(&(@tenth in titles(&1))),
               "the chain was not drawn open: #{inspect(titles(AppReset.todos()))}"

        assert @eleventh not in titles(AppReset.todos()), "an eleventh level was drawn"
        assert AppReset.wait_for_text_matching?(~r/^#{@note}$/)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the note on the tenth level is pressed", context do
        index = Enum.find_index(titles(AppReset.todos()), &(&1 == @tenth))
        {_x, y} = AppReset.row_point(index)
        Probes.click(@note_x, y + @note_dy)
        {:ok, context}
      end

      then_ "that TODO opens in the pane, listing the next level", context do
        tenth = AppReset.todo!(@tenth)

        assert AppReset.wait_for_view(&(&1.selected_uuid == tenth.uuid)),
               "pressing the note did not open #{@tenth}"

        assert AppReset.wait_for_text?(@eleventh),
               "the pane does not list #{@eleventh}"

        {:ok, context}
      end

      then_ "the note beside the pane still reads in full", context do
        Process.sleep(500)

        cut =
          Enum.filter(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, "2 more"))

        assert cut == [@note], "the note is drawn as #{inspect(cut)}"
        {:ok, context}
      end
    end
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)
end
