defmodule TodoMe.CalendarIgnoresListKeysSpex do
  @moduledoc """
  In Calendar view the list's keys do nothing: they act on the list's
  cursor, which the calendar doesn't show.

  From QA B-296 (found shift 20261016-212001, fixed shift 20261017-011001):
  with the list's cursor on "Cancelled thing" (no date, so not on the
  calendar), `c` then `space` completed it, silently: the calendar keeps
  the keyboard's `:list` focus, so every list key ran on the hidden cursor.
  Driven by real keystrokes; the check is the store.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  defp statuses(todos), do: Map.new(todos.all, &{&1.title, &1.status})

  spex "The calendar ignores the list's keys", tags: [:calendar, :keyboard] do
    scenario "space, >, <, j, x and e in the calendar, then c back to the list" do
      given_ "the list's cursor on \"Cancelled thing\", then `c` for the calendar", context do
        AppReset.reset!()
        AppReset.reset_view!()
        cancelled = AppReset.todo!("Cancelled thing")
        TodoStore.set_cursor(cancelled.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == cancelled.uuid))
        before = AppReset.todos()

        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
        {:ok, Map.merge(context, %{cursor: cancelled.uuid, before: before})}
      end

      when_ "the list's keys are pressed in the calendar", context do
        Keyboard.type(" ")
        Keyboard.type(">")
        Keyboard.type("<")
        Keyboard.type("j")
        Keyboard.type("x")
        Keyboard.type("e")
        Process.sleep(300)
        TodoStore.sync()
        ViewStore.sync()
        {:ok, context}
      end

      then_ "no status, the cursor, nor the view changed (QA B-296)", context do
        after_ = AppReset.todos()

        assert statuses(after_) == statuses(context.before),
               "a list key changed a status in the calendar: " <>
                 inspect(statuses(after_) |> Enum.reject(&(&1 in statuses(context.before))))

        assert after_.cursor == context.cursor, "a list key moved the hidden cursor"

        view = AppReset.view()
        assert view.mode == :calendar
        assert view.dialog == nil, "a list key opened #{inspect(view.dialog)} in the calendar"
        assert view.selected_uuid == nil, "a list key opened a TODO in the calendar"
        {:ok, context}
      end

      then_ "`c` still goes back to the list", context do
        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :list)), "`c` no longer leaves the calendar"
        {:ok, context}
      end
    end
  end
end
