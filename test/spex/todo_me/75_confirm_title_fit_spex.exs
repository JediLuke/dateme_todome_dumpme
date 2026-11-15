defmodule TodoMe.ConfirmTitleFitSpex do
  @moduledoc """
  A title too long for the delete or complete confirm is shortened there
  with a "…", as the list row and the details heading shorten it, instead
  of being cut mid-word at a fixed 52 characters with nothing to say so.

  From QA B-121 (shift 20261014-071001): "Delete this TODO?" over a
  300-character title showed its first 52 characters and stopped, so the
  question read as if that were the whole title.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @title String.duplicate("Supercalifragilistic", 15)
  @child "a subtask that keeps it open"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The delete and complete confirms shorten a long title with a …",
    description: "the confirm names the TODO, and says when it couldn't name all of it",
    tags: [:delete, :complete, :details] do
    scenario "a 300-character title with an open subtask" do
      given_ "the long-titled TODO is open in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.create_todo(%{title: @title, description: ""})

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "the long-titled fixture was never created"

        todo = AppReset.todo!(@title)
        TodoStore.add_subtask(todo.uuid, @child)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child))
               end),
               "the subtask fixture was never created"

        Process.sleep(300)
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"
        Process.sleep(400)
        {:ok, Map.put(context, :todo, todo)}
      end

      when_ "the pane's Delete button is pressed", context do
        AppReset.click_element_at!(:delete_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete))
        {:ok, context}
      end

      then_ "the delete confirm's title ends in …", context do
        assert_shortened_in_confirm("Delete this TODO?")
        {:ok, context}
      end

      when_ "Keep is pressed, then the pane's Complete button", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_delete_no)
        assert AppReset.wait_for_view(&is_nil(&1.dialog))
        Process.sleep(400)
        AppReset.click_element_at!(:complete_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        {:ok, context}
      end

      then_ "the complete confirm's title ends in … too, and nothing was written", context do
        assert_shortened_in_confirm("Complete this TODO?")
        todo = AppReset.todo!(@title)
        refute todo.status == "done"
        refute Map.get(todo, :deleted?, false)
        {:ok, context}
      end
    end
  end

  # The row and the pane's heading already end in "…", and a closed confirm
  # is parked off-screen with its text still drawn, so a count alone can't
  # tell which confirm drew what. The 52-character cut is the discriminator:
  # neither confirm may draw it.
  defp assert_shortened_in_confirm(question) do
    assert AppReset.wait_for_text?(question)

    cut = String.slice(@title, 0, 52)

    refute poll_texts(fn texts -> if cut in texts, do: true end, 10),
           "the confirm cuts the title at 52 characters with no …: #{inspect(cut)}"

    shortened =
      poll_texts(fn texts ->
        found =
          Enum.filter(
            texts,
            &(String.starts_with?(&1, "Supercali") and String.ends_with?(&1, "…"))
          )

        if length(found) >= 3, do: found
      end)

    assert shortened,
           "expected a shortened title in the row, the heading and the confirm: " <>
             inspect(Enum.filter(texts(), &String.starts_with?(&1, "Supercali")))

    refute @title in texts(), "the whole 300-character title is drawn on one line"
  end

  defp texts, do: ScenicMcp.Query.text_with_positions() |> Enum.map(& &1.text)

  defp poll_texts(fun, tries \\ 30) do
    case fun.(texts()) do
      nil when tries > 0 ->
        Process.sleep(100)
        poll_texts(fun, tries - 1)

      result ->
        result
    end
  end
end
