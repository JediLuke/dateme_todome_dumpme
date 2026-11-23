defmodule TodoMe.DeleteKeyboardSpex do
  @moduledoc """
  A delete can be confirmed, and declined, without the mouse.

  From QA B-039 (shift 20261013-123001): `x` opened "Delete this TODO?",
  Esc kept the TODO, but nothing on the keyboard could answer Delete, so a
  keyboard-only delete was impossible despite PR-KEY-01.

  From QA B-092 (shift 20261014-003001): `x` on a cursor with no pane open
  opened the details pane to ask, and Keep or Esc left that pane open on a
  TODO the user never opened. Changing your mind now leaves the list as it
  was.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "x, then Enter, deletes the open TODO",
    description: "Esc keeps it; Enter confirms; the status bar says which is which",
    tags: [:delete, :keyboard] do
    scenario "the confirmation answered from the keyboard" do
      when_ "a TODO is open and x is pressed", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        AppReset.click_todo!("Cancelled thing")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        uuid = AppReset.view().selected_uuid
        Process.sleep(400)
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "the confirm offers both answers" do
        assert AppReset.wait_for_text?("Delete this TODO?")
        assert AppReset.wait_for_on_screen?([:confirm_delete_no]), "the confirm is not on screen"
        # Enter presses the ringed button, which starts on Delete (QA Q-022).
        # T-98: the confirm's keys were a status-bar hint; the bar draws none.
        assert AppReset.view().dialog == :confirm_delete, "the store has no confirm open"
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"

        :ok
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        {:ok, context}
      end

      then_ "the TODO is kept", context do
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid))
        {:ok, context}
      end

      when_ "x is pressed again and answered with Enter", context do
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is deleted and the dialog and the pane close", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end),
               "Enter in the confirmation did not delete the TODO"

        assert AppReset.wait_for_view(fn view ->
                 is_nil(view.dialog) and is_nil(view.selected_uuid)
               end)

        {:ok, context}
      end

      when_ "Enter is pressed again with no dialog up", context do
        before = length(AppReset.todos().all)
        Keyboard.chord(:key_enter)
        Process.sleep(500)
        {:ok, Map.put(context, :before, before)}
      end

      then_ "nothing else is deleted", context do
        assert length(AppReset.todos().all) == context.before
        {:ok, context}
      end
    end

    scenario "x from the list, with nothing open, asks without opening anything" do
      when_ "the cursor is on a TODO, the pane is closed, and x is pressed", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        uuid = AppReset.view().selected_uuid
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> is_nil(view.selected_uuid) end)
        assert AppReset.todos().cursor == uuid
        Process.sleep(300)
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "the question names the cursor's TODO, and no pane opened behind it" do
        assert AppReset.wait_for_text?("Delete this TODO?")
        assert AppReset.wait_for_on_screen?([:confirm_delete_no]), "the confirm is not on screen"
        assert AppReset.wait_for_text?("Old idea")
        assert is_nil(AppReset.view().selected_uuid), "x opened the details pane to ask"
        :ok
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        {:ok, context}
      end

      then_ "the TODO is kept and the list is as it was: no pane", context do
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid))
        Process.sleep(300)

        assert is_nil(AppReset.view().selected_uuid),
               "Esc left a details pane open on a TODO that was never opened"

        assert AppReset.view().focus == :list
        {:ok, context}
      end

      when_ "x is pressed again and Keep is clicked", context do
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        Process.sleep(400)
        AppReset.click_element_at!(:confirm_delete_no)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        {:ok, context}
      end

      then_ "Keep, too, leaves no pane open", context do
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid))
        Process.sleep(300)

        assert is_nil(AppReset.view().selected_uuid),
               "Keep left a details pane open on a TODO that was never opened"

        {:ok, context}
      end

      when_ "x is pressed a third time and answered with Enter", context do
        Keyboard.chord(:key_x)
        assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the cursor's TODO is the one deleted", context do
        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end),
               "Enter did not delete the cursor's TODO"

        assert length(AppReset.todos().all) == 8
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        {:ok, context}
      end
    end
  end
end
