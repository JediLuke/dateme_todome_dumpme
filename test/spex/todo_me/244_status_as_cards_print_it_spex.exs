defmodule TodoMe.StatusAsCardsPrintItSpex do
  @moduledoc """
  QA B-357: the cards and the Status list say "In progress", yet typing
  `status:"In progress"` into the bar matched nothing: only `tag:` took
  its value out of the quotes, and `status:` knew only `in_progress`, so
  the whole term fell through to free text no title contains.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The bar takes a status as the cards print it",
    description: "status:\"In progress\", typed with real keys, lists the In progress TODOs",
    tags: [:query, :qa] do
    scenario "status:\"In progress\", then status:\"done\"" do
      when_ "status:\"In progress\" is typed into the bar with real keys", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type(~s(status:"In progress"))
        {:ok, context}
      end

      then_ "the list holds exactly the In progress TODOs", context do
        doing =
          AppReset.todos().all
          |> Enum.filter(&(&1.status == "in_progress"))
          |> Enum.map(& &1.uuid)
          |> Enum.sort()

        assert doing != [], "the fixture has no In progress TODO to find"

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == ~s(status:"In progress") and
                   Enum.sort(Enum.map(todos.visible, & &1.uuid)) == doing
               end),
               "status:\"In progress\" did not list the In progress TODOs: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, &{&1.title, &1.status}))

        {:ok, context}
      end

      when_ "the bar is emptied and status:\"done\" typed", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type(~s(status:"done"))
        {:ok, context}
      end

      then_ "a quoted one-word value means what it means unquoted", context do
        done =
          AppReset.todos().all
          |> Enum.filter(&(&1.status == "done"))
          |> Enum.map(& &1.uuid)
          |> Enum.sort()

        assert done != [], "the fixture has no Done TODO to find"

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == ~s(status:"done") and
                   Enum.sort(Enum.map(todos.visible, & &1.uuid)) == done
               end),
               "status:\"done\" did not list the Done TODOs: search = " <>
                 "#{inspect(AppReset.todos().search)}, visible = " <>
                 inspect(Enum.map(AppReset.todos().visible, &{&1.title, &1.status}))

        {:ok, context}
      end
    end
  end
end
