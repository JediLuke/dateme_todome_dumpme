defmodule TodoMe.SearchPopupLabelFitsSpex do
  @moduledoc """
  A long label offered by the search bar's `tag:` popup stays inside the
  popup, cut with "…", and pressing its row still searches the whole label.

  From QA B-214 (shift 20261015-130001): the popup is 380 px wide, but its
  rows drew each `tag:` label at full length, so a 60-character label ran
  out past the popup's right edge over the list. Typed with real key
  presses; the row is pressed by mouse; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Long label holder"
  @label "a-label-long-enough-to-run-past-the-search-popups-right-edge"
  # Theme.font_size(:small), the popup's type size; a row's text starts 8 px
  # into its row rect.
  @size 12
  @inset 8

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    TodoStore.create_todo(%{title: @title, description: "", tags: [@label]})

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == @title)) end),
           "the labelled TODO was never created"

    :ok
  end

  defp field(map, key), do: Map.get(map, key) || Map.get(map, to_string(key))

  defp row_bounds do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = to_string(field(e, :id))
        String.contains?(id, "bar_suggest") and String.contains?(id, @label)
      end)

    assert element, "no popup row for the label"
    b = field(element, :bounds)
    {field(b, :left), field(b, :top), field(b, :width), field(b, :height)}
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  defp drawn_label, do: Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^tag:a-label/))

  spex "A long label fits the search popup",
    description: "the `tag:` row cuts a long label with … and still searches all of it",
    tags: [:query, :tags] do
    scenario "a 60-character label offered by `tag:a-lab`" do
      given_ "the list with the search bar pressed", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@title)
        AppReset.focus_field!(:search_field)
        {:ok, context}
      end

      when_ "`tag:a-lab` is typed", context do
        Keyboard.type("tag:a-lab")
        {:ok, context}
      end

      then_ "the label's row draws it inside the popup, ending in …", context do
        assert AppReset.wait_for_text_matching?(~r/^tag:a-label/), "the popup offered no label"
        label = drawn_label()
        {_left, _top, width, _height} = row_bounds()

        assert @inset + text_width(label) <= width - 4,
               "#{inspect(label)} is #{round(text_width(label))} px from #{@inset} px in, " <>
                 "in a #{round(width)} px row"

        assert String.ends_with?(label, "…"), "the cut label has no …: #{inspect(label)}"
        {:ok, context}
      end

      when_ "the row is pressed", context do
        # The bar's semantic bounds are its own; on screen the popup sits under
        # the bar (10..42 since the title bar went, T-95 part 2) and the
        # label's is its only row, 26 px tall.
        Probes.click(60, 44 + 15)
        {:ok, context}
      end

      then_ "the bar searches the whole label and finds its TODO", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "tag:#{@label} " and
                   Enum.map(todos.visible, & &1.title) == [@title]
               end),
               "the pick did not search the whole label: search = " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end
    end

    scenario "the label on its list row, with the details pane narrowing the list" do
      given_ "the whole list", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_todos(&(length(&1.visible) > 1)), "the search was not cleared"
        {:ok, context}
      end

      when_ "the TODO is opened by its row", context do
        uuid = AppReset.todo!(@title).uuid
        AppReset.click_todo!(@title)

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "the row press opened nothing"

        {:ok, context}
      end

      then_ "the narrowed row still shows the label, cut with …", context do
        assert AppReset.wait_for_text_matching?(~r/^a-label.*…$/),
               "no cut label on the row: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "a-label")))

        {:ok, context}
      end
    end
  end
end
