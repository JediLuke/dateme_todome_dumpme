defmodule TodoMe.LimitFacetsOfferedSpex do
  @moduledoc """
  QA B-354: `oldest:` and `random:` parse, and the Filter box's "Oldest 20"
  and "Random 20" presets write them, yet the bar offered nothing for "ol"
  or "ra": the two facets had no suggestion row, so Tab completed nothing
  and only someone who already knew the word could type it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The bar offers every limit facet",
    description: "\"ol\" and \"ra\" Tab-complete to oldest: and random:",
    tags: [:query, :qa] do
    scenario "ol, Tab, 2; then ra, Tab, 3" do
      when_ "\"ol\" is typed into the bar with real keys and Tab pressed", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("ol")
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes oldest:, and a count limits the list to it", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "oldest:" end),
               "Tab did not complete `ol`: search = #{inspect(AppReset.todos().search)}"

        Keyboard.type("2")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "oldest:2" and length(todos.visible) == 2
               end),
               "oldest:2 did not list two TODOs: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title))

        {:ok, context}
      end

      when_ "the bar is emptied, \"ra\" typed and Tab pressed", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("ra")
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes random:, and a count samples that many", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "random:" end),
               "Tab did not complete `ra`: search = #{inspect(AppReset.todos().search)}"

        Keyboard.type("3")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "random:3" and length(todos.visible) == 3
               end),
               "random:3 did not list three TODOs: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title))

        {:ok, context}
      end
    end
  end
end
