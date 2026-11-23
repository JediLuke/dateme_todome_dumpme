defmodule TodoMe.StatusBarTextThatFitsSpex do
  @moduledoc """
  The status bar draws text exactly as wide as its room whole: the search
  count's quoted query (`0 matching "<query>"`) and a message naming a
  TODO (`Deleted "<title>"`), not the text less its last letter and a "…".

  From QA B-384 (shift 20261018-053001): the bar's `quoted/3` and `fit/3`
  called `FontMetrics.shorten/5` directly, which keeps room for its "…"
  even when the text fits.

  Black-box, as spex 267 and 270: a 300-character probe shows how many
  glyphs each place has room for (the cut keeps all it can); a probe of
  exactly that many glyphs must then be drawn whole.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @count "0 matching \""
  @deleted "Deleted \""
  @prefix "Fit probe "

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp probe(length), do: @prefix <> String.duplicate("x", length - String.length(@prefix))

  # The quoted text of the drawn run that starts with `lead`, or nil.
  defp quoted(lead) do
    Enum.find_value(ScenicMcp.Query.rendered_text_list(), fn run ->
      if String.starts_with?(run, lead),
        do: run |> String.replace_prefix(lead, "") |> String.replace_suffix("\"", "")
    end)
  end

  defp wait_for_quoted(lead, pred) do
    Enum.find_value(1..30, fn _try ->
      q = quoted(lead)
      if q && pred.(q), do: q, else: Process.sleep(100) && nil
    end)
  end

  # Typed into the search bar as a person does, over whatever it held.
  defp search!(text) do
    AppReset.reset_view!()
    assert AppReset.wait_for_on_screen?([:search_field])
    Process.sleep(300)
    AppReset.click_element_at!(:search_field)
    Process.sleep(300)
    Keyboard.chord(:key_a, [:ctrl])
    Keyboard.type(text)
  end

  # Renames `current` to `title` as another client, opens it and presses
  # the pane's Delete, then the confirm's.
  defp delete_as!(current, title) do
    MemexSeeder.rename_as_another_client!(current, title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the pane did not open"
    assert AppReset.wait_for_on_screen?([:delete_todo]), "the pane has no Delete"
    Process.sleep(300)
    AppReset.click_element_at!(:delete_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete did not ask"
    Process.sleep(300)
    AppReset.click_element_at!(:confirm_delete_yes)
    assert AppReset.wait_for_view(&(&1.dialog == nil)), "the confirm's Delete did nothing"
  end

  spex "Status bar text exactly as wide as its room is drawn whole",
    description: "the search count and a Deleted message keep text that fits",
    tags: [:search, :status_bar, :delete] do
    scenario "a query typed at exactly the search count's room" do
      given_ "a 300-character query that matches nothing", context do
        AppReset.reset!()
        search!(probe(300))
        cut = wait_for_quoted(@count, &String.ends_with?(&1, "…"))
        assert cut, "the count never quoted the long query cut: #{inspect(quoted(@count))}"
        {:ok, Map.put(context, :room, String.length(cut))}
      end

      when_ "a query of exactly that many glyphs is typed instead", context do
        title = probe(context.room)
        search!(title)
        wait_for_quoted(@count, &(&1 == title))
        {:ok, Map.put(context, :title, title)}
      end

      then_ "the count quotes all of it", context do
        assert quoted(@count) == context.title,
               "a #{context.room}-glyph query that fits was cut: #{inspect(quoted(@count))}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end

    # QA F-004 (T-67): the bar keeps a trailing space for the caret (old
    # Q-052, a suggestion pick leaves one); the count quotes the query as
    # it reads.
    scenario "a query typed with a trailing space is quoted without it" do
      when_ "\"cobalt \" is typed into the search bar", context do
        AppReset.reset!()
        search!("cobalt ")

        assert AppReset.wait_for_todos(&(&1.search == "cobalt ")),
               "the bar did not hold \"cobalt \": #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      then_ "the count quotes \"cobalt\", with no space before the closing quote", context do
        run =
          Enum.find_value(1..30, fn _try ->
            Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^\d+ matching "cobalt/)) ||
              (Process.sleep(100) && nil)
          end)

        assert run, "no search count quoting cobalt was drawn"
        assert run =~ ~r/^\d+ matching "cobalt"$/, "the count was drawn as #{inspect(run)}"
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a TODO deleted with a title of exactly the message's room" do
      given_ "a TODO with a 300-character title is deleted", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?("Water the plants")
        delete_as!("Water the plants", probe(300))
        cut = wait_for_quoted(@deleted, &String.ends_with?(&1, "…"))
        assert cut, "the message never named the long title cut: #{inspect(quoted(@deleted))}"
        # The title is squeezed into the whole room (T-158), "…" and all, so
        # a title as many glyphs long as the cut makes the line exactly its
        # room.
        {:ok, Map.put(context, :room, String.length(cut))}
      end

      when_ "another TODO, renamed to exactly that many glyphs, is deleted", context do
        title = probe(context.room)
        delete_as!("Pay the electricity bill", title)
        wait_for_quoted(@deleted, &(&1 == title))
        {:ok, Map.put(context, :title, title)}
      end

      then_ "the message names all of it", context do
        assert quoted(@deleted) == context.title,
               "a #{context.room}-glyph title that fits was cut: #{inspect(quoted(@deleted))}"

        {:ok, context}
      end
    end
  end
end
