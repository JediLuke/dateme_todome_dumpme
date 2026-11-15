defmodule TodoMe.LongTitleSpex do
  @moduledoc """
  A title wider than the details pane is shortened in its header, as the
  list row shortens it, instead of running under the × and off the window.

  From QA B-038 (shift 20261013-123001): a 300-character title saved through
  the editor was drawn whole as the details heading.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "A 300-character title is shortened in the details header",
    description: "the heading ends in an ellipsis; the stored title is whole",
    tags: [:details, :edit] do
    scenario "a long title typed into the editor and saved" do
      when_ "the title is replaced with 300 characters and saved", context do
        # 300 characters, ending in a letter: the store trims a trailing space.
        title = String.slice(String.duplicate("Long title words ", 20), 0, 299) <> "x"
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        # One run in four lost the edit: wait for the editor itself.
        assert AppReset.wait_for_text?("Editing")
        Process.sleep(500)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type(title)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(
                 fn todos ->
                   Enum.any?(todos.all, &(&1.title == title))
                 end,
                 10_000
               ),
               "the long title never reached the store: #{inspect(Enum.map(AppReset.todos().all, & &1.title))}"

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, Map.put(context, :title, title)}
      end

      then_ "neither the row nor the heading draws it whole", context do
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"

        shortened =
          poll_texts(fn texts ->
            found =
              Enum.filter(
                texts,
                &(String.starts_with?(&1, "Long title") and String.ends_with?(&1, "…"))
              )

            if length(found) >= 2 and context.title not in texts, do: found
          end)

        refute context.title in texts(),
               "the 300-character title is drawn on one line, under the × and off the window"

        assert shortened,
               "expected an ellipsised title in the row and the heading: #{inspect(texts())}"

        {:ok, context}
      end
    end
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
