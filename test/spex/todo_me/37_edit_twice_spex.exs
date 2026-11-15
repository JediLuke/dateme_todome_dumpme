defmodule TodoMe.EditTwiceSpex do
  @moduledoc """
  Editing the open TODO a second time, keyboard only: `e`, type, Ctrl+S, and
  again.

  From QA B-030 (shift 20261013-111001): the first `e` put the caret in the
  title, but after a Save or a Cancel every later `e` opened an editor whose
  title had no keyboard. The typing went nowhere and Ctrl+S did nothing.
  Focus was already `:details`, so the second `e` changed nothing the root
  routes on.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Editing the same TODO twice from the keyboard",
    description: "every e gives the title the keyboard, after a save and after a cancel",
    tags: [:edit, :details, :keyboard] do
    scenario "save, then edit again" do
      when_ "a TODO is edited and saved twice with e, typing and Ctrl+S", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        edit_and_save(" A")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Old idea A"))
               end),
               "the first edit did not save"

        edit_and_save(" B")
        {:ok, context}
      end

      then_ "the second edit reached the record too", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Old idea A B"))
               end),
               "the second `e` left the title without the keyboard: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end
    end

    scenario "cancel, then edit again" do
      when_ "an edit is cancelled with Esc and the TODO edited again", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea A B")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        Process.sleep(400)

        edit_and_save(" C")
        {:ok, context}
      end

      then_ "the edit after the cancel saved", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Old idea A B C"))
               end),
               "after a cancel, `e` left the title without the keyboard: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        {:ok, context}
      end
    end
  end

  defp edit_and_save(suffix) do
    Keyboard.chord(:key_e)
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(500)
    Keyboard.type(suffix)
    Process.sleep(300)
    Keyboard.chord(:key_s, [:ctrl])
    Process.sleep(500)
  end
end
