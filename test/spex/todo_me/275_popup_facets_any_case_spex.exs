defmodule TodoMe.PopupFacetsAnyCaseSpex do
  @moduledoc """
  QA B-387: the bar reads `Status:done` and `IS:open` in any case (QA
  B-063), and B-358 made the popup offer values whatever their case, but a
  facet's own name was still offered only for a lower-case start: `s`
  showed `status:`, `S` or `St` showed nothing, so Tab had nothing to
  complete and the half-typed word stayed free text.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The bar's popup offers a facet whatever the case it is typed in",
    description: "St, typed with real keys, completes to status: with Tab",
    tags: [:query, :qa] do
    scenario "a capital first letter" do
      when_ "St is typed into the bar with real keys, then Tab", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("St")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "St" end)
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes it to status:", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:" end),
               "Tab did not complete St: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      when_ "do is typed after it, then Tab again", context do
        Keyboard.type("do")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:do" end)
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "the bar lists the Done TODOs", context do
        wanted =
          AppReset.todos().all
          |> Enum.filter(&(&1.status == "done"))
          |> Enum.map(& &1.uuid)
          |> Enum.sort()

        assert wanted != [], "the fixture has no done TODO to find"

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "status:done " and
                   Enum.sort(Enum.map(todos.visible, & &1.uuid)) == wanted
               end),
               "status:done did not apply: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end
    end
  end
end
