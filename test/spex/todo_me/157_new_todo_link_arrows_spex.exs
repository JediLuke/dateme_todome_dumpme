defmodule TodoMe.NewTodoLinkArrowsSpex do
  @moduledoc """
  Down and Up walk the New TODO dialog's `[[` picker, and Enter picks the
  row they lit, not always the first. The description's caret stays at the
  end of the `[[query` while they do, so an Up on a second line doesn't
  carry the link up to the first.

  From QA B-075's leftover (keyboard, low per U-009). `[[pla` offers two
  TODOs in the fixture: "Water the plants", then "Plan the cobalt
  expedition". Typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Link arrows 157"
  @cobalt "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "Down and Up in the New TODO dialog's [[ link picker",
    description: "Enter picks the row Down lit, at the caret, on the query's own line",
    tags: [:links, :create, :new_todo, :keyboard] do
    scenario "on a second line, Up then Down lights the second row; Enter links it there" do
      given_ "a new TODO's description has the keyboard", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(400)
        Keyboard.type(@title)
        Process.sleep(200)
        AppReset.click_element_at!(:description_field)
        Process.sleep(300)
        {:ok, Map.put(context, :cobalt, AppReset.todo!(@cobalt))}
      end

      when_ "a first line, Enter, then see [[pla, Up, Down and Enter", context do
        Keyboard.type("first line")
        Keyboard.chord(:key_enter)
        Keyboard.type("see [[pla")
        assert AppReset.wait_for_text?("Link to — click"), "[[pla listed no TODOs"
        Process.sleep(300)

        for key <- [:key_up, :key_down] do
          Keyboard.chord(key)
          Process.sleep(200)
        end

        Keyboard.chord(:key_enter)
        Process.sleep(400)
        {:ok, context}
      end

      and_ "typing goes on, and Ctrl+Enter creates", context do
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the second row is linked on the second line, the typing after it", context do
        expected = "first line\nsee [#{@cobalt}](memex://#{context.cobalt.uuid}) X"

        assert AppReset.wait_for_todos(fn _todos ->
                 match?(%{data: ^expected}, created(@title))
               end),
               "stored #{inspect(created(@title) && created(@title).data)}, " <>
                 "expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
