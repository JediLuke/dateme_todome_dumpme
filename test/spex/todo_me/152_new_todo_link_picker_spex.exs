defmodule TodoMe.NewTodoLinkPickerSpex do
  @moduledoc """
  The New TODO dialog's `[[` picker: typing `[[` and three letters in the
  description lists the TODOs it could link in the similar titles' column,
  and a press on one (or Enter for the first) replaces the `[[query` with
  `[Title](memex://<uuid>)`, the caret just after it. Esc closes only the
  list. Create keeps the link exactly.

  From QA B-075 (INBOX U-007: "typing `[[` in a description opens a title
  picker"): until shift 20261015-233001 only the details editor had it.
  Typed with real key presses; the row is picked by mouse, as the user works.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @tap "Fix the leaking tap"
  @plants "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # The dialog open with `title` typed, the keyboard in its description.
  defp describe!(title) do
    AppReset.reset!()
    AppReset.reset_view!()
    AppReset.click_element_at!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    Process.sleep(400)
    Keyboard.type(title)
    Process.sleep(200)
    AppReset.click_element_at!(:description_field)
    Process.sleep(300)
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "The New TODO dialog's [[ link picker",
    description: "a TODO picked from the dialog description's [[ list is linked by uuid",
    tags: [:links, :create, :new_todo] do
    scenario "a press on a listed TODO links it; typing goes on; Ctrl+Enter creates" do
      given_ "a new TODO's description has the keyboard", context do
        describe!("Link pick 152")
        {:ok, Map.put(context, :tap, AppReset.todo!(@tap))}
      end

      when_ "see [[ is typed", context do
        Keyboard.type("see [[")
        {:ok, context}
      end

      then_ "the column asks for three letters", context do
        assert AppReset.wait_for_text?("Link a TODO: type 3+ letters of its title"),
               "[[ opened no link list"

        {:ok, context}
      end

      when_ "lea is typed and the first row pressed", context do
        Keyboard.type("lea")
        assert AppReset.wait_for_text?("Link to — click"), "[[lea listed no TODOs"
        Process.sleep(300)
        AppReset.click_element_at!(:similar_todo_0)
        Process.sleep(500)
        {:ok, context}
      end

      and_ "typing goes on, and Ctrl+Enter creates", context do
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the new TODO's description holds the link and the typing after it", context do
        expected = "see [#{@tap}](memex://#{context.tap.uuid}) X"

        assert AppReset.wait_for_todos(fn _todos ->
                 match?(%{data: ^expected}, created("Link pick 152"))
               end),
               "stored #{inspect(created("Link pick 152") && created("Link pick 152").data)}, " <>
                 "expected #{inspect(expected)}"

        {:ok, context}
      end
    end

    scenario "Esc closes only the list; typing opens it again, and Enter picks" do
      given_ "a new TODO's description has the keyboard", context do
        describe!("Link enter 152")
        {:ok, Map.put(context, :plants, AppReset.todo!(@plants))}
      end

      when_ "[[wat is typed and Esc pressed", context do
        Keyboard.type("[[wat")
        assert AppReset.wait_for_text?("Link to — click"), "[[wat listed no TODOs"
        Keyboard.chord(:key_esc)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the list is gone and the dialog, draft and all, is still open", context do
        refute AppReset.wait_for_text?("Link to — click", 300), "Esc left the link list up"
        assert AppReset.view().dialog == :new_todo, "Esc closed the dialog"
        {:ok, context}
      end

      when_ "er is typed and Enter pressed, then Ctrl+Enter", context do
        Keyboard.type("er")
        assert AppReset.wait_for_text?("Link to — click"), "typing did not reopen the list"
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(500)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the link replaced [[water, with no newline", context do
        expected = "[#{@plants}](memex://#{context.plants.uuid})"

        assert AppReset.wait_for_todos(fn _todos ->
                 match?(%{data: ^expected}, created("Link enter 152"))
               end),
               "stored #{inspect(created("Link enter 152") && created("Link enter 152").data)}, " <>
                 "expected #{inspect(expected)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
