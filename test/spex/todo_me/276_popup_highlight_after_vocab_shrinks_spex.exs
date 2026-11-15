defmodule TodoMe.PopupHighlightAfterVocabShrinksSpex do
  @moduledoc """
  QA B-388: the bar's popup redraws when another memex client changes the
  labels it offers (QA B-131), but the row Down had highlighted was kept
  by number. With the last `tag:` row lit and that label removed
  elsewhere, the highlight pointed past the end of the list, and Tab
  completed "nothing": the toolbar crashed on `complete_suggestion(nil)`.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    MemexSeeder.write_as_another_client!("Old idea", "spex 276", ["zz-one"])
    MemexSeeder.write_as_another_client!("Read Widgex guide", "spex 276", ["zz-two"])
    :ok
  end

  defp uuid_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).uuid

  spex "A lit popup row that another client removes doesn't break Tab",
    description: "tag:zz, Down twice, zz-two removed elsewhere, Tab",
    tags: [:query, :qa] do
    scenario "the highlighted label goes" do
      when_ "tag:zz is typed with real keys and Down lights its second row", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("tag:zz")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "tag:zz" end)
        assert AppReset.wait_for_text?("tag:zz-two"), "the popup never offered tag:zz-two"
        Keyboard.chord(:key_down)
        Process.sleep(150)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "another client removes zz-two, and Tab is pressed", context do
        MemexSeeder.write_as_another_client!("Read Widgex guide", "spex 276, again", [])

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &("zz-two" in &1.tags))
               end)

        Process.sleep(500)
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "Tab completes the one label left, and the bar lists its TODO", context do
        holder = uuid_of("Old idea")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "tag:zz-one " and Enum.map(todos.visible, & &1.uuid) == [holder]
               end),
               "Tab did not complete tag:zz-one: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      then_ "the bar still takes typing", context do
        Keyboard.type("water")

        assert AppReset.wait_for_todos(fn todos -> todos.search == "tag:zz-one water" end),
               "the bar took no typing after Tab: search = #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end
    end
  end
end
