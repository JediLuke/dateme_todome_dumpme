defmodule TodoMe.SearchWhileEditingSpex do
  @moduledoc """
  With the details editor open, a press on the search bar gives the bar the
  keyboard: what you type searches, and the editor's draft is left alone.

  From QA B-269 (shift 20261016-070001): the press also landed on the tools
  bar's bare background, whose "keep typing" (B-185) made the pane hand the
  keyboard back to the editor 120 ms later, though focus had moved to the
  search. The bar was drawn focused, its popup open, and `water` went into
  the title. Typed with real key presses; the bar and Save are pressed by
  mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "search while editing",
    description: "a press on the search bar mid-edit takes the keyboard from the editor",
    tags: [:search, :edit, :focus] do
    scenario "a title draft, then the search bar pressed and typed into" do
      given_ "the source's title is being edited, with a draft", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        Keyboard.type(" DRAFT")
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the search bar is pressed and water typed", context do
        AppReset.click_element_at!(:search_field)
        # Past the pane's 120 ms hand-back, which is what took the keys.
        Process.sleep(500)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the search reads water, and Save keeps the draft as typed", context do
        assert AppReset.wait_for_todos(&(&1.search == "water")),
               "the search reads #{inspect(AppReset.todos().search)}, not \"water\""

        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFT"
               end),
               "stored title #{inspect(stored(context.uuid).title)}"

        {:ok, context}
      end
    end
  end
end
