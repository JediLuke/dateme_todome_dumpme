defmodule TodoMe.SpacedTagSearchSpex do
  @moduledoc """
  QA B-066. Tags keep spaces and commas exactly as typed (Q-004), so the
  query bar's `tag:` facet must find them. Picking `tag:deep work` from the
  bar's own popup used to split at the space: `tag:deep` plus the free text
  `work`, and "No TODOs match".
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Spaced tag probe"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp visible_titles, do: Enum.map(AppReset.todos().visible, & &1.title)

  spex "A tag with a space can be searched",
    description: "the bar's tag suggestion finds a TODO tagged `deep work`",
    tags: [:query, :tags] do
    scenario "a spaced tag picked from the popup, then typed in quotes" do
      given_ "a TODO created through the dialog with the tag `deep work`", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)

        Keyboard.type(@title)
        # Tab ring: title → description → tags (B-024).
        Keyboard.chord(:key_tab)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        Keyboard.type("deep work")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and "deep work" in &1.tags))
               end),
               "the dialog did not create the tagged TODO: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end

      when_ "`tag:dee` is typed and the popup's first row clicked", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("tag:dee")
        Process.sleep(500)
        # The popup sits under the bar (10..42 since T-95 part 2); rows are 26px.
        Probes.click(60, 44 + 15)
        {:ok, context}
      end

      then_ "the bar holds the quoted tag and the list shows the tagged TODO", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == ~s(tag:"deep work" ) and
                   Enum.map(todos.visible, & &1.title) == [@title]
               end),
               "picking the spaced tag did not find its TODO: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = #{inspect(visible_titles())}"

        {:ok, context}
      end

      when_ "the bar is cleared and an open quote typed, `tag:\"deep w`", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        Keyboard.type(~s(tag:"deep w))
        Process.sleep(500)
        Probes.click(60, 44 + 15)
        {:ok, context}
      end

      then_ "the half-typed quoted value still completes to the whole tag", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == ~s(tag:"deep work" ) and
                   Enum.map(todos.visible, & &1.title) == [@title]
               end),
               "the quoted fragment did not complete: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = #{inspect(visible_titles())}"

        MemexSeeder.reset!()
        {:ok, context}
      end
    end

    # QA B-135: the bar stripped every `"` from a value, so a label holding a
    # quote could not be found, not even by picking it from the popup.
    scenario "a tag with a quote in it, picked from the popup" do
      given_ "a TODO created through the dialog with the tag `say \"hi\"`", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)

        Keyboard.type("Quoted tag probe")
        Keyboard.chord(:key_tab)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        Keyboard.type(~s(say "hi"))
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == "Quoted tag probe" and ~s(say "hi") in &1.tags)
                 )
               end),
               "the dialog did not create the TODO with the quoted tag: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Quoted tag probe")))

        {:ok, context}
      end

      when_ "`tag:say` is typed and the popup's first row clicked", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("tag:say")
        Process.sleep(500)
        Probes.click(60, 44 + 15)
        {:ok, context}
      end

      then_ "the list shows exactly the TODO with that tag", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.map(todos.visible, & &1.title) == ["Quoted tag probe"]
               end),
               "picking the quoted tag did not find its TODO: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = #{inspect(visible_titles())}"

        MemexSeeder.reset!()
        {:ok, context}
      end
    end
  end
end
