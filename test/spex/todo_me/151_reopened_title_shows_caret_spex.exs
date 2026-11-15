defmodule TodoMe.ReopenedTitleShowsCaretSpex do
  @moduledoc """
  After a TODO whose title is wider than the field is created, the next
  New TODO dialog's empty title field shows its caret at its left edge.

  From QA B-251 (B-245's twin): the dialog's fields are live components
  that keep their scroll across close and open, and the open's text put
  moved the caret but not the scroll, so the focused, empty title field
  stayed scrolled about 600 px and showed no caret until a key was typed.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @long_title "Long title " <> String.duplicate("W", 100) <> " end"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A reopened New TODO shows its title caret",
    description: "the title field drops the last title's scroll",
    tags: [:create, :new_todo] do
    scenario "a long title created, then New TODO again" do
      given_ "a TODO created with a title wider than the field", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(400)
        Keyboard.type(@long_title)
        Process.sleep(300)

        assert poll(fn -> (offset_x(:title_field) || 0) > 0 end),
               "typing the long title never scrolled the field"

        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn t -> Enum.any?(t.all, &(&1.title == @long_title)) end),
               "Enter did not create the long title"

        {:ok, context}
      end

      when_ "New TODO is opened again", context do
        Process.sleep(400)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not reopen"
        {:ok, context}
      end

      then_ "the empty title field shows its start, where its caret is", context do
        assert poll(fn -> offset_x(:title_field) == 0 end),
               "the empty title field is still scrolled " <>
                 "#{inspect(offset_x(:title_field))} px: its caret is off its left edge"

        Keyboard.chord(:key_esc)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # As spex 143: a field's horizontal scroll, read from its process. Only
  # scene processes are asked: a `:sys` call to every process timed out.
  defp offset_x(id) do
    Process.list()
    |> Enum.filter(&scene?/1)
    |> Enum.find_value(fn pid ->
      try do
        case :sys.get_state(pid, 500) do
          %{assigns: %{state: %{id: ^id, scroll: %{offset_x: x}}}} -> x
          _ -> nil
        end
      catch
        _, _ -> nil
      end
    end)
  end

  defp scene?(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dict} -> Keyword.get(dict, :"$initial_call") == {Scenic.Scene, :init, 1}
      nil -> false
    end
  end

  defp poll(fun, tries \\ 20) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && poll(fun, tries - 1)
    end
  end
end
