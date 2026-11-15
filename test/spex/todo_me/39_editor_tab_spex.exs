defmodule TodoMe.EditorTabSpex do
  @moduledoc """
  Tab and Shift+Tab in the details editor, keyboard only.

  From QA B-032 (shift 20261013-114001): Tab did nothing in the details
  editor, so whatever came next landed in the title and the description
  could only be reached with the mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Tab moves between the title and the description",
    description: "a keyboard-only user can edit both fields of an open TODO",
    tags: [:edit, :details, :keyboard] do
    scenario "e, Tab, type, Shift+Tab, type, Ctrl+S" do
      when_ "both fields are edited by Tab alone", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)

        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.chord(:key_end)
        Keyboard.type(" more")
        Process.sleep(300)
        Keyboard.chord(:key_tab, [:shift])
        Process.sleep(300)
        Keyboard.type(" again")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "each field got its own text, with no tab characters", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "Old idea again" and
                     todo.data == "no priority, needs triage more"
                 end)
               end),
               "Tab didn't move between the fields: " <>
                 inspect(
                   AppReset.todos().all
                   |> Enum.filter(&String.starts_with?(&1.title, "Old idea"))
                   |> Enum.map(&{&1.title, &1.data})
                 )

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end
    end
  end
end
