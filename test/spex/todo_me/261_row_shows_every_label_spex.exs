defmodule TodoMe.RowShowsEveryLabelSpex do
  @moduledoc """
  A label added to a TODO that already has one shows on its list row even
  when the row's chip space can't hold it whole: cut with "…" (or counted
  as "+N" when several are left over), never left out.

  From QA B-377: with the details pane open, "Fix the leaking tap"'s row
  drew its date label alone after a long second label was added and saved
  through the editor; only the editor showed the TODO had it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Fix the leaking tap"
  @label "q261-a-very-long-label-that-keeps-going-and-going"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A row shows every label",
    description: "a second label too long for the row's chips is cut, not dropped",
    tags: [:tags, :list, :edit, :mouse] do
    scenario "a long label added in the editor shows, cut, on the row beside the pane" do
      given_ "\"#{@title}\" is open in the pane, with its date label", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@title)
        Process.sleep(300)
        AppReset.click_todo!(@title)
        todo = AppReset.todo!(@title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        assert Enum.count(todo.tags, &(&1 != "#TODO")) == 1
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "Edit is pressed, the label typed in Tags with Enter, and Save pressed", context do
        assert AppReset.wait_for_on_screen?([:edit_todo])
        AppReset.click_element_at!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        AppReset.focus_field!(:tag_editor)
        Process.sleep(200)
        Keyboard.type(@label)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        AppReset.click_element_at!(:save_todo)
        assert AppReset.wait_for_view(&(not &1.editing?)), "Save did not save: still editing"
        {:ok, context}
      end

      then_ "the store has the label, and the row draws it cut with …", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and @label in &1.tags))
               end),
               "the label never reached the store"

        # The viewer draws it whole; only the row's chip is cut.
        assert AppReset.wait_for_text_matching?(~r/^q261-a-very.*…$/),
               "no row chip starting q261-a-very… is drawn"

        {:ok, context}
      end
    end
  end
end
