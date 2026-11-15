defmodule TodoMe.PasteInvalidUtf8Spex do
  @moduledoc """
  A paste that isn't valid UTF-8 lands as text, and the field lives on.

  From QA B-445 (shift 20261019-041001): `xclip -o` hands back whatever
  bytes the clipboard holds, and a Latin-1 `é` (or any stray byte) pasted
  into a text field killed it on its next render
  (`UnicodeConversionError` in contrib's `Folding.indent/1`). The New TODO
  title then took no keys or clicks, even after Cancel and `n` again, until
  the app restarted.

  The clipboard is set raw, through contrib's own System adapter, because
  the app's adapter would clean the bytes on the way back and the wait for
  the selection could never match them. Whatever was on that clipboard
  before is put back afterwards.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias ScenicWidgets.Clipboard.System, as: RawClipboard
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    previous = RawClipboard.paste()

    on_exit(fn ->
      case previous do
        {:ok, text} -> RawClipboard.copy(text)
        _nothing -> :ok
      end
    end)

    :ok
  end

  # xclip owns the selection only after it has read all of stdin: wait until
  # the clipboard really holds the bytes.
  defp copy_raw!(bytes) do
    :ok = RawClipboard.copy(bytes)

    assert Enum.any?(1..40, fn _ ->
             RawClipboard.paste() == {:ok, bytes} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(bytes)}"
  end

  spex "Invalid UTF-8 paste",
    description: "bytes that aren't UTF-8 paste as Latin-1 and the field keeps working",
    tags: [:clipboard] do
    scenario "a Latin-1 title pasted into the New TODO dialog" do
      given_ "the dialog open, and Latin-1 bytes on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy_raw!(<<"Caf", 0xE9, " cr", 0xE8, "me", 0xFF>>)
        {:ok, context}
      end

      when_ "it is pasted, more is typed after it, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.type(" ok")
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the title is stored as the Latin-1 reading, with the typing after it",
            context do
        found? =
          AppReset.wait_for_todos(fn todos ->
            Enum.any?(todos.all, &String.starts_with?(&1.title, "Caf"))
          end)

        if not found? do
          flunk("no TODO was created; the dialog is #{inspect(AppReset.view().dialog)}")
        end

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Caf"))
        assert todo.title == "Café crèmeÿ ok", "title stored as #{inspect(todo.title)}"
        {:ok, context}
      end
    end

    scenario "a Latin-1 query pasted into the search bar" do
      given_ "the search bar focused, and Latin-1 bytes on the clipboard", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        copy_raw!(<<"Wat", 0xE9>>)
        {:ok, context}
      end

      when_ "Ctrl+V, then Backspace", context do
        Keyboard.chord(:key_v, [:ctrl])

        assert AppReset.wait_for_todos(fn todos -> todos.search == "Waté" end),
               "the search is #{inspect(AppReset.todos().search)}"

        Keyboard.chord(:key_backspace)
        {:ok, context}
      end

      then_ "the field still edits: the search is \"Wat\" and finds the TODO", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "Wat" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Water the plants"]
        TodoStore.set_search("")
        {:ok, context}
      end
    end
  end
end
