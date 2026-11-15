defmodule TodoMe.BusyMemexErrorLineSpex do
  @moduledoc """
  A write the memex refuses says so on the status bar, in one line a
  person can read.

  From QA B-435 (shift 20261019-005001, P2-01 pass 3): with another
  program holding the memex's write lock, a press on a row's checkbox was
  refused correctly, but the status bar read "! Database busy" with the
  SQL statement (`UPDATE "tidbits" SET …`) drawn as a second line, cut in
  half by the window's bottom edge.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @title "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp todo, do: Enum.find(TodoStore.sync().all, &(&1.title == @title))

  defp error_runs,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^! |UPDATE|tidbits/))

  spex "A busy memex's write error",
    description: "is one readable line with no SQL in it, and the next write clears it",
    tags: [:list, :complete, :status_bar, :memex, :persistence] do
    scenario "another program holds the memex while a checkbox is pressed" do
      given_ "the 9-TODO fixture under All, and another program holding the write lock",
             context do
        AppReset.reset!()
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all and is_nil(&1.last_error)))
        assert todo().status != "done"
        release = MemexSeeder.hold_write_lock_as_another_client!()
        {:ok, Map.put(context, :release, release)}
      end

      when_ "#{@title}'s checkbox is pressed", context do
        AppReset.click_checkbox!(@title)

        if not AppReset.wait_for_todos(&is_binary(&1.last_error), 6_000) do
          context.release.()
          flunk("the refused write was never reported")
        end

        {:ok, context}
      end

      then_ "the error is one line, without the SQL", context do
        error = TodoStore.sync().last_error
        on_screen? = AppReset.wait_for_text_matching?(~r/^! Database busy$/)
        drawn = error_runs()
        context.release.()

        if error =~ "\n" or error =~ "UPDATE" or not on_screen? or
             Enum.any?(drawn, &(&1 =~ ~r/UPDATE|tidbits/)) do
          flunk("last_error #{inspect(error)}; drawn #{inspect(drawn)}")
        end

        assert todo().status != "done"
        {:ok, context}
      end

      then_ "once the lock goes, the same press completes it and clears the error", context do
        AppReset.click_checkbox!(@title)

        assert AppReset.wait_for_todos(fn snap ->
                 is_nil(snap.last_error) and
                   Enum.any?(snap.all, &(&1.title == @title and &1.status == "done"))
               end),
               "after the lock: last_error #{inspect(TodoStore.sync().last_error)}"

        {:ok, context}
      end
    end
  end
end
