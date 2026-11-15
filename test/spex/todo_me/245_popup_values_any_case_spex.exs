defmodule TodoMe.PopupValuesAnyCaseSpex do
  @moduledoc """
  QA B-358: the bar reads `status:Done` and `status:"done"` (QA B-063,
  B-357), but its popup offered values only for a lower-case, unquoted
  start. `status:D` and `status:"bl` showed no popup at all, so Tab had
  nothing to complete and the term stayed half-typed.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp uuids_with(status) do
    AppReset.todos().all
    |> Enum.filter(&(&1.status == status))
    |> Enum.map(& &1.uuid)
    |> Enum.sort()
  end

  defp assert_lists!(search, status) do
    wanted = uuids_with(status)
    assert wanted != [], "the fixture has no #{status} TODO to find"

    assert AppReset.wait_for_todos(fn todos ->
             todos.search == search and Enum.sort(Enum.map(todos.visible, & &1.uuid)) == wanted
           end),
           "Tab did not complete to #{inspect(search)}: search = " <>
             "#{inspect(AppReset.todos().search)}, visible = " <>
             inspect(Enum.map(AppReset.todos().visible, &{&1.title, &1.status}))
  end

  spex "The bar's popup offers values for what the bar accepts",
    description: "status:D and status:\"bl, typed with real keys, complete with Tab",
    tags: [:query, :qa] do
    scenario "a capital, then an opening quote" do
      when_ "status:D is typed into the bar with real keys", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("status:D")
        {:ok, context}
      end

      then_ "the popup offers status:done", context do
        assert AppReset.wait_for_text?("status:done"),
               "no status:done row under status:D: #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      when_ "Tab is pressed", context do
        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "the bar completes it and lists the Done TODOs", context do
        assert_lists!("status:done ", "done")
        {:ok, context}
      end

      when_ "the bar is emptied and status:\"bl typed, then Tab", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type(~s(status:"bl))

        assert AppReset.wait_for_text?("status:blocked"),
               "no status:blocked row under status:\"bl"

        Keyboard.chord(:key_tab)
        {:ok, context}
      end

      then_ "an opening quote narrows as a bare value does", context do
        assert_lists!("status:blocked ", "blocked")
        {:ok, context}
      end
    end
  end
end
