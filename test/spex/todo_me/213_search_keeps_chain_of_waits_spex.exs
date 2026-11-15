defmodule TodoMe.SearchKeepsChainOfWaitsSpex do
  @moduledoc """
  Under the Default sort a search keeps the order of a chain of waits even
  when it hides the chain's middle: a TODO that waits, through a hidden
  TODO, on another that matches is still drawn after it.

  From QA B-322 (P2-05 pass 2, scale): with Bulk row 101..159 each waiting
  on the next, searching "Bulk row 15" drew 115 above the 150-159 it waits
  on, because only the links between the matches were counted.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @waiting "Water the plants"
  @middle "Old idea"
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp titles(todos), do: Enum.map(todos.visible, & &1.title)

  defp index(todos, title), do: Enum.find_index(titles(todos), &(&1 == title))

  spex "A search keeps a chain of waits in order",
    description: "a wait through a TODO the search hides still orders the matches",
    tags: [:links, :list, :search, :sort] do
    scenario "\"#{@waiting}\" waits on \"#{@middle}\", which waits on \"#{@blocker}\"" do
      given_ "the chain, stored by another client, under the Default sort", context do
        AppReset.reset!()
        TodoStore.set_sort(:default)
        MemexSeeder.add_blocker_as_another_client!(@waiting, @middle)
        MemexSeeder.add_blocker_as_another_client!(@middle, @blocker)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.sort == :default and
                   index(todos, @blocker) < index(todos, @middle) and
                   index(todos, @middle) < index(todos, @waiting)
               end),
               "the unfiltered order ignores the chain: #{inspect(titles(AppReset.todos()))}"

        {:ok, context}
      end

      when_ "\"the\" is typed into the search bar, which hides \"#{@middle}\"", context do
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("the")
        {:ok, context}
      end

      then_ "\"#{@waiting}\" is still drawn after \"#{@blocker}\"", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "the" and index(todos, @middle) == nil and
                   is_integer(index(todos, @waiting)) and is_integer(index(todos, @blocker))
               end),
               "the search did not land: #{inspect(AppReset.todos().search)}, " <>
                 "#{inspect(titles(AppReset.todos()))}"

        todos = AppReset.todos()

        assert index(todos, @waiting) > index(todos, @blocker),
               "the waiting TODO jumped above its blocker: #{inspect(titles(todos))}"

        {:ok, context}
      end
    end
  end
end
