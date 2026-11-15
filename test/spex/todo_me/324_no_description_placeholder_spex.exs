defmodule TodoMe.NoDescriptionPlaceholderSpex do
  @moduledoc """
  A TODO with no description says "(no description)" in its details pane.

  From QA B-450 (shift 20261019-062001): the pane drew the placeholder only
  for a description that was never set (`nil`), but the New TODO dialog
  stores `""` when nothing is typed, and the editor stores `""` when the
  text is cleared. Every TODO made or emptied in the app showed a blank
  box instead, as if its text had failed to draw.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Nothing more to say"
  @placeholder ~r/^\(no description\)$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open!(title) do
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(title)} did not open it"

    uuid
  end

  spex "No description",
    description: "a TODO whose description is empty says so in its pane",
    tags: [:details, :new_todo, :edit] do
    scenario "a TODO created with nothing in its description" do
      given_ "a TODO made in the New TODO dialog from a title alone", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(300)
        Keyboard.type(@title)
        Process.sleep(200)
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "the dialog made no TODO"

        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        refute AppReset.wait_for_text_matching?(@placeholder, 300)
        {:ok, context}
      end

      when_ "its row is pressed", context do
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, open!(@title))}
      end

      then_ "its pane says \"(no description)\"", context do
        assert AppReset.wait_for_text_matching?(@placeholder),
               "stored: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).data)}"

        {:ok, context}
      end
    end

    scenario "a description cleared in the editor" do
      given_ "Water the plants open in the editor", context do
        AppReset.reset!()
        Process.sleep(300)
        uuid = open!("Water the plants")
        Process.sleep(400)
        refute AppReset.wait_for_text_matching?(@placeholder, 300)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "its description is selected, deleted, and Saved", context do
        AppReset.click_element_at!(:description_editor)
        Process.sleep(300)
        Keyboard.chord(:key_a, [:ctrl])
        Process.sleep(100)
        Keyboard.chord(:key_backspace)
        Process.sleep(300)
        Probes.click_element("save_todo")
        assert AppReset.wait_for_view(&(not &1.editing?)), "Save did not close the editor"
        {:ok, context}
      end

      then_ "the description is stored empty and the pane says \"(no description)\"",
            context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.data == ""))
               end),
               "the description was not emptied"

        assert AppReset.wait_for_text_matching?(@placeholder)
        {:ok, context}
      end
    end
  end
end
