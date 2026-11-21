defmodule TodoMe.TagPopupScrollsSpex do
  @moduledoc """
  The search popup lists a `tag:` vocabulary longer than its eight rows by
  scrolling: the wheel over it, or Down past its last row, brings the rest
  into view, a press on a scrolled-in row searches that label, and the
  wheel over the popup leaves the TODO list behind it where it was.

  From QA B-363 (shift 20261017-202001): `QueryLang.suggest/3` cut every
  list at eight rows, so with twelve labels `tag:` offered the first eight
  and nothing said there were more. A mouse-only user could not filter by
  the ninth label at all; the wheel over the popup scrolled the list
  underneath instead. Typed with real key presses, wheel and presses by
  real pointer events, asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Many labels holder"
  @labels for n <- 1..12, do: "label-" <> String.pad_leading("#{n}", 2, "0")
  @bulk 40
  # The popup sits 2 px under the bar (10..42 since T-95 part 2); its rows are 26 px, and the
  # eighth, its last, is 7 rows below the first.
  @first_row_y 44 + 15
  @last_row_y @first_row_y + 7 * 26
  # Inside the popup's rows, and right of the popup on the list's first row.
  @popup_point [x: 200, y: 180]
  @probe_point {1400, 150}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_bulk!(@bulk)
    TodoStore.create_todo(%{title: @title, description: "", tags: @labels})

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == @title)) end),
           "the labelled TODO was never created"

    :ok
  end

  defp drawn?(text), do: text in ScenicMcp.Query.rendered_text_list()

  defp type_tag_facet! do
    AppReset.reset_view!()
    AppReset.focus_field!(:search_field)
    Process.sleep(200)
    Keyboard.type("tag:")
    assert AppReset.wait_for_text?("tag:label-01"), "`tag:` offered no labels"
  end

  spex "A long tag vocabulary scrolls in the search popup",
    description: "every label is reachable from `tag:`, by the wheel or by Down",
    tags: [:query, :tags, :scroll] do
    scenario "the wheel over the popup scrolls it, not the list behind it" do
      given_ "`tag:` typed into the bar, twelve labels on offer", context do
        AppReset.reset_view!()
        before = AppReset.row_owner_at(@probe_point)
        type_tag_facet!()

        assert AppReset.wait_for_text_matching?(~r/1-8 of 12$/),
               "the popup does not say it shows 8 of 12 labels"

        refute drawn?("tag:label-12"), "all twelve labels are drawn in an eight-row popup"
        {:ok, Map.put(context, :before, before)}
      end

      when_ "the wheel turns down over the popup", context do
        AppReset.scroll_list(-10, @popup_point)
        {:ok, context}
      end

      then_ "the last labels scroll in and the first scroll out", context do
        assert AppReset.wait_for_text?("tag:label-12"), "the wheel never brought label-12 in"
        assert AppReset.wait_for_text_matching?(~r/5-12 of 12$/), "the popup's count is stale"
        refute drawn?("tag:label-01"), "label-01 is still drawn: the popup did not scroll"
        {:ok, context}
      end

      then_ "the list behind the popup did not move", context do
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        after_ = AppReset.row_owner_at(@probe_point)
        assert context.before != nil, "nothing owned #{inspect(@probe_point)} before the wheel"

        assert after_ == context.before,
               "the wheel over the popup scrolled the list behind it"

        {:ok, context}
      end
    end

    scenario "a press on a scrolled-in label searches it" do
      given_ "the popup scrolled to its end", context do
        type_tag_facet!()
        AppReset.scroll_list(-10, @popup_point)
        assert AppReset.wait_for_text?("tag:label-12"), "the wheel never brought label-12 in"
        {:ok, context}
      end

      when_ "the popup's last row, label-12, is pressed", context do
        Probes.click(60, @last_row_y)
        {:ok, context}
      end

      then_ "the bar searches label-12 and finds its TODO", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "tag:label-12 " and
                   Enum.map(todos.visible, & &1.title) == [@title]
               end),
               "the press did not search label-12: search = " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end
    end

    scenario "Down past the eighth row walks on to the twelfth" do
      given_ "`tag:` typed into the bar", context do
        type_tag_facet!()
        {:ok, context}
      end

      when_ "Down is pressed twelve times, then Enter", context do
        for _ <- 1..12, do: Keyboard.chord(:key_down)
        assert AppReset.wait_for_text?("tag:label-12"), "the popup did not follow the highlight"
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the bar searches label-12", context do
        assert AppReset.wait_for_todos(&(&1.search == "tag:label-12 ")),
               "Enter did not complete label-12: search = " <> inspect(AppReset.todos().search)

        {:ok, context}
      end
    end
  end
end
