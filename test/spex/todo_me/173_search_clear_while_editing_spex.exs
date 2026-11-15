defmodule TodoMe.SearchClearWhileEditingSpex do
  @moduledoc """
  With the details editor open, a search typed and then cleared with its
  × hands the keyboard back to the editor: the next keys type there.

  From QA B-270 (shift 20261016-070001): the × blurred the search field,
  focus fell to `:list`, which takes no typing while editing, and the next
  keys reached neither the search nor the editor. Typed with real key
  presses; the bar, the × and Save are pressed by mouse.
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

  spex "search cleared while editing",
    description: "the search's × mid-edit gives the keyboard back to the editor",
    tags: [:search, :edit, :focus] do
    scenario "a title draft, a search typed, then × and more typing" do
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

      when_ "water is searched, the × pressed, and Q typed", context do
        AppReset.click_element_at!(:search_field)
        Process.sleep(500)
        Keyboard.type("water")
        assert AppReset.wait_for_todos(&(&1.search == "water")), "water was not searched"
        AppReset.click_element_at!(:clear_search)
        assert AppReset.wait_for_todos(&(&1.search == "")), "the × did not clear the search"
        Process.sleep(500)
        Keyboard.type("Q")
        {:ok, context}
      end

      then_ "Q joins the title draft, and Save stores it", context do
        Process.sleep(300)
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFTQ"
               end),
               "stored title #{inspect(stored(context.uuid).title)}; search " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end
    end
  end
end
