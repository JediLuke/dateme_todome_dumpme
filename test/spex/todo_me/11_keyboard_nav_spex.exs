defmodule TodoMe.KeyboardNavSpex do
  @moduledoc """
  Keyboard navigation, the feature specced in flamelex and shipped in none of
  the four earlier iterations.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Keyboard navigation", description: "j/k/home/end move a visible cursor", tags: [:keys] do
    scenario "moving down and up" do
      given_ "a known order", context do
        TodoStore.set_sort(:title_asc)
        TodoStore.set_cursor(nil)
        {:ok, Map.put(context, :titles, Enum.map(AppReset.todos().visible, & &1.title))}
      end

      when_ "j is pressed three times", context do
        Enum.each(1..3, fn _ ->
          Probes.send_keys("j", [])
          Process.sleep(150)
        end)

        {:ok, context}
      end

      then_ "the cursor is on the third row", context do
        todos = AppReset.todos()
        assert cursor_index(todos) == 2
        assert Enum.at(context.titles, 2) == cursor_title(todos)
        {:ok, context}
      end

      when_ "k is pressed twice", context do
        Enum.each(1..2, fn _ ->
          Probes.send_keys("k", [])
          Process.sleep(150)
        end)

        {:ok, context}
      end

      then_ "the cursor is on the first row", context do
        todos = AppReset.todos()
        assert cursor_index(todos) == 0
        assert cursor_title(todos) == hd(context.titles)
        {:ok, context}
      end
    end

    scenario "the cursor clamps rather than wrapping" do
      when_ "k is pressed at the top", context do
        Probes.send_keys("k", [])
        Process.sleep(300)
        {:ok, context}
      end

      then_ "it stays on the first row rather than jumping to the last" do
        todos = AppReset.todos()
        assert cursor_index(todos) == 0
        :ok
      end
    end

    scenario "home and end" do
      when_ "end is pressed", context do
        Probes.send_keys("end", [])
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the cursor is on the last visible row" do
        todos = AppReset.todos()
        assert cursor_index(todos) == length(todos.visible) - 1
        :ok
      end

      when_ "home is pressed", context do
        Probes.send_keys("home", [])
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the cursor is back at the top" do
        todos = AppReset.todos()
        assert cursor_index(todos) == 0
        :ok
      end
    end

    scenario "the cursor survives the collection changing under it" do
      when_ "the cursor is set and the query narrowed", context do
        todo = AppReset.todo!("Water the plants")
        TodoStore.set_cursor(todo.uuid)
        AppReset.todos()
        Probes.send_keys("slash", [])
        Process.sleep(300)
        Probes.send_text("cobalt")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the cursor points at something that is actually visible" do
        todos = AppReset.todos()
        assert todos.cursor != nil
        assert Enum.any?(todos.visible, &(&1.uuid == todos.cursor))
        :ok
      end
    end
  end

  defp cursor_title(todos) do
    case Enum.find(todos.visible, &(&1.uuid == todos.cursor)) do
      nil -> nil
      todo -> todo.title
    end
  end

  # Computed here rather than borrowed from TodoMe.Core: a spex is a black-box
  # test and the boundary keeps it honest.
  defp cursor_index(todos) do
    Enum.find_index(todos.visible, &(&1.uuid == todos.cursor))
  end
end
