defmodule TodoMe.NewTodoUndoSpex do
  @moduledoc """
  Ctrl+Z and Ctrl+Shift+Z in the New TODO dialog's fields, and a new draft
  that starts with no history.

  From QA F-010 (T-75, shift 20261120-205401): Ctrl+Z did nothing in New
  TODO's Title or Description, so a word replaced by a selection and one
  stray key was gone for good. The fields now undo by themselves
  (contrib's `undo_keys: true`). They outlive a draft, which is why the old
  loop took the dialog's own Ctrl+Z clause back out (B-160): after Create,
  `n`, Ctrl+Z brought back the last TODO's title. So a thrown-away draft
  (Create or Cancel) takes the fields' history with it.

  Each Ctrl+Z is one step: a second binding (a host clause as well as the
  field's own) would undo two, and the stored title would show it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))
  defp titles, do: inspect(Enum.map(AppReset.todos().all, & &1.title))

  defp open_new_todo! do
    AppReset.click_element_at!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    Process.sleep(400)
  end

  defp create!(title) do
    AppReset.click_element_at!(:create_todo)

    assert AppReset.wait_for_todos(fn _ -> stored(title) end),
           "no TODO titled #{inspect(title)} was stored: " <> titles()

    assert AppReset.wait_for_view(&(&1.dialog != :new_todo)), "New TODO did not close"
  end

  spex "Ctrl+Z undoes in New TODO, one step a press, and never into an old draft",
    description: "undo and redo in Title and Description; Create and Cancel clear the history",
    tags: [:new_todo, :edit, :keyboard] do
    scenario "a title replaced by one stray key comes back, and redo replays it" do
      given_ "New TODO is open", context do
        AppReset.reset_view!()
        open_new_todo!()
        {:ok, context}
      end

      when_ "the title is typed, selected, overtyped, undone, redone and undone", context do
        Keyboard.type("Book the ferry to Skye")
        Process.sleep(200)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("x")
        Process.sleep(200)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(200)
        Keyboard.chord(:key_z, [:ctrl, :shift])
        Process.sleep(200)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(200)
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.type("pack rope")
        Process.sleep(200)
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(300)
        {:ok, context}
      end

      then_ "Create stores the old title and the description one letter short", context do
        create!("Book the ferry to Skye")

        assert stored("Book the ferry to Skye").data == "pack rop",
               "Ctrl+Z in Description: stored " <>
                 inspect(stored("Book the ferry to Skye").data)

        {:ok, context}
      end
    end

    scenario "after Create, Ctrl+Z in the next draft brings nothing back" do
      when_ "New TODO opens again and Ctrl+Z is pressed before typing", context do
        open_new_todo!()
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(300)
        Keyboard.type("Ferry tickets")
        Process.sleep(300)
        {:ok, context}
      end

      then_ "Create stores only what was typed", context do
        create!("Ferry tickets")
        {:ok, context}
      end
    end

    scenario "after Cancel, likewise" do
      when_ "a draft is typed and cancelled, then New TODO opens and Ctrl+Z", context do
        open_new_todo!()
        Keyboard.type("thrown away")
        Process.sleep(300)
        AppReset.click_element_at!(:cancel_todo)
        assert AppReset.wait_for_view(&(&1.dialog != :new_todo)), "Cancel did not close"
        open_new_todo!()
        Keyboard.chord(:key_z, [:ctrl])
        Process.sleep(300)
        Keyboard.type("Rope")
        Process.sleep(300)
        {:ok, context}
      end

      then_ "Create stores only what was typed, and nothing was cancelled into storage",
            context do
        create!("Rope")

        refute Enum.any?(AppReset.todos().all, &String.contains?(&1.title, "thrown")),
               "the cancelled draft reached storage: " <> titles()

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
