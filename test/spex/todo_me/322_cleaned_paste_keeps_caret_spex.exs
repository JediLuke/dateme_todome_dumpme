defmodule TodoMe.CleanedPasteKeepsCaretSpex do
  @moduledoc """
  A paste the app cleans (two lines made one, a tab made a space) into the
  middle of a one-line field leaves the caret just after the pasted text,
  so the next letter lands there.

  From QA B-448 (shift 20261019-052001): the clean text was put back with
  the caret at the field's end, so after two lines pasted into the middle
  of a New TODO title, the next letter went on the title's end. Typed with
  real key presses; the clipboard is put back afterwards.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    clipboard = ScenicWidgets.Clipboard.adapter()
    previous = clipboard.paste()

    on_exit(fn ->
      case previous do
        {:ok, text} -> clipboard.copy(text)
        _nothing -> :ok
      end
    end)

    :ok
  end

  # xclip owns the selection only after it has read all of stdin (spex 56).
  defp copy!(text) do
    clipboard = ScenicWidgets.Clipboard.adapter()
    :ok = clipboard.copy(text)

    assert Enum.any?(1..40, fn _ ->
             clipboard.paste() == {:ok, text} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(text)}"
  end

  defp right!(n), do: Enum.each(1..n, fn _ -> Keyboard.chord(:key_right) end)

  spex "A cleaned paste keeps the caret",
    description: "two lines, a tab or an ESC pasted mid-field, then a letter typed",
    tags: [:clipboard, :new_todo, :details, :search] do
    scenario "two lines pasted into the middle of a New TODO title" do
      given_ "the dialog open with \"Buy milk\" typed, the caret after \"Buy \"", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.type("Buy milk")
        Keyboard.chord(:key_home)
        right!(4)
        copy!("fresh\ncold ")
        {:ok, context}
      end

      when_ "Ctrl+V, then Z typed, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the Z follows the pasted text", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title =~ "Buy fresh cold"))
               end),
               "no TODO from the dialog: " <> inspect(Enum.map(AppReset.todos().all, & &1.title))

        titles = Enum.map(AppReset.todos().all, & &1.title)
        assert "Buy fresh cold Zmilk" in titles, "titles: #{inspect(titles)}"
        {:ok, context}
      end
    end

    scenario "a tabbed word pasted at the start of the details editor's title" do
      given_ "Write TodoMe spex in the editor, the caret at the title's start", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?("Write TodoMe spex")
        Process.sleep(300)
        AppReset.click_todo!("Write TodoMe spex")
        uuid = AppReset.todo!("Write TodoMe spex").uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        Process.sleep(400)
        Keyboard.chord(:key_home)
        copy!("Now\t")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Ctrl+V, then Z typed, then Ctrl+S", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S did not save"
        {:ok, context}
      end

      then_ "the tab is a space and the Z follows it", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.title =~ "Now"))
               end),
               "the paste never reached the title"

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        assert todo.title == "Now ZWrite TodoMe spex", "title stored as #{inspect(todo.title)}"
        {:ok, context}
      end
    end

    scenario "a control character pasted into the middle of a search" do
      given_ "cobalt searched, the caret after \"cob\", an ESC on the clipboard", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end)
        Keyboard.chord(:key_home)
        right!(3)
        copy!("x\ey")
        {:ok, context}
      end

      when_ "Ctrl+V, then Z typed", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.type("Z")
        {:ok, context}
      end

      then_ "the ESC is gone and the Z follows the paste", context do
        assert AppReset.wait_for_todos(fn todos -> String.contains?(todos.search, "Z") end),
               "the Z never reached the search: #{inspect(AppReset.todos().search)}"

        assert AppReset.todos().search == "cobxyZalt",
               "the search is #{inspect(AppReset.todos().search)}"

        TodoStore.set_search("")
        {:ok, context}
      end
    end
  end
end
