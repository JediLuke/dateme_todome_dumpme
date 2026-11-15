defmodule TodoMe.PickerSlippedSpaceSpex do
  @moduledoc """
  A space typed after a part-word in a picker is read as a slip, even when
  the query's other words still match: "bulk row 01 " finds what "bulk row
  01" finds, so Enter picks "Bulk row 010", not "Bulk row 001".

  From QA B-263 (B-195's slip rule ran only when nothing matched at all).
  Driven through the New TODO dialog's "Make subtask of…" field; the `[[`
  picker and the pane's field share the same matching. Typed with real key
  presses, the trailing space included.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @child "Hang this off row ten"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A slipped space in a picker",
    description: "a trailing space after a part-word keeps what the part-word found",
    tags: [:subtasks, :create] do
    scenario "bulk row 01 then a space, then Enter, picks Bulk row 010" do
      given_ "the New TODO dialog's Make subtask of… holds \"bulk row 01 \"", context do
        MemexSeeder.reset_with_bulk!(20)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Bulk row 001")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type(@child)
        Process.sleep(200)
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("bulk row 01 ")

        assert AppReset.wait_for_text?("Make subtask of — click to choose"),
               "typing \"bulk row 01 \" into Make subtask of… listed no TODOs"

        {:ok, Map.put(context, :parent, AppReset.todo!("Bulk row 010"))}
      end

      when_ "Enter takes the first row, and Create is pressed", context do
        Process.sleep(200)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_text_matching?(~r/^↳ Bulk row \d+$/),
               "Enter picked nothing from the candidates"

        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the new TODO hangs off Bulk row 010", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child))
               end),
               "Create made no TODO"

        child = Enum.find(AppReset.todos().all, &(&1.title == @child))
        picked = Enum.find(AppReset.todos().all, &(&1.uuid == subtask_of(child)))

        assert subtask_of(child) == context.parent.uuid,
               "the space dropped the part-word: Enter picked #{inspect(picked && picked.title)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end
end
