defmodule TodoMe.LongDescriptionSpex do
  @moduledoc """
  A description longer than the viewer says so instead of stopping short.

  From QA B-033 (shift 20261013-114001): the details viewer drew as many
  lines as fitted and silently dropped the rest, so a long description read
  exactly as if it ended there.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @rows 22

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "A long description shows how much is hidden",
    description: "the viewer marks the lines it can't fit",
    tags: [:details, :edit] do
    scenario "a 23-line description typed into the editor" do
      when_ "the description gains #{@rows} lines and is saved", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Plan the cobalt expedition")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.chord(:key_end)

        for row <- 1..@rows do
          Keyboard.chord(:key_enter)
          Keyboard.type("row #{row}")
        end

        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   is_binary(todo.data) and String.ends_with?(todo.data, "row #{@rows}")
                 end)
               end),
               "the long description never reached the store"

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end

      then_ "the viewer marks the hidden lines, and the count adds up", context do
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"

        marker =
          poll_texts(fn texts -> Enum.find(texts, &Regex.match?(~r/^\+ \d+ more lines/, &1)) end)

        assert marker, "no '+ N more lines' marker under a description that doesn't fit"

        [hidden] = Regex.run(~r/\d+/, marker) |> Enum.map(&String.to_integer/1)
        drawn = Enum.count(texts(), &Regex.match?(~r/^row \d+$/, &1))

        # The first line ("a distinctive phrase…") plus the drawn rows plus
        # the hidden ones is the whole description.
        assert 1 + drawn + hidden == 1 + @rows,
               "marker says #{hidden} hidden, #{drawn} rows drawn, of #{@rows}"

        refute "row #{@rows}" in texts(), "the last row is drawn, so nothing was hidden"
        {:ok, context}
      end
    end
  end

  spex "A word wider than the viewer wraps instead of running off it",
    description: "an unbroken word is broken across lines, all of it drawn",
    tags: [:details, :edit] do
    scenario "a 300-character word typed into the editor" do
      when_ "the description gains one 300-character word and is saved", context do
        word = String.duplicate("abcdefghij", 30)
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.chord(:key_end)
        Keyboard.chord(:key_enter)
        Keyboard.type(word)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(is_binary(&1.data) and String.ends_with?(&1.data, word)))
               end),
               "the long word never reached the store"

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, Map.put(context, :word, word)}
      end

      then_ "the word is drawn in pieces that add up to all of it", context do
        assert AppReset.wait_for_text?("Description")
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the details pane is not open"

        pieces =
          poll_texts(fn texts ->
            case Enum.filter(texts, &Regex.match?(~r/^[a-j]{10,}$/, &1)) do
              [] -> nil
              found -> found
            end
          end)

        assert pieces, "the word isn't drawn at all"

        refute context.word in pieces,
               "the 300-character word is drawn on one line, out of the box"

        assert Enum.sum(Enum.map(pieces, &String.length/1)) == String.length(context.word),
               "the pieces don't add up to the word: #{inspect(Enum.map(pieces, &String.length/1))}"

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
