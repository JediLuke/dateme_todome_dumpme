defmodule TodoMe.ClipboardFailureSpex.NoClipboard do
  @moduledoc false
  # A machine with no clipboard tool: what the contrib adapter returns when
  # it finds none of wl-clipboard, xclip or xsel.
  def copy(_text), do: {:error, {:executable_not_found, ["xclip", "xsel", "wl-copy"]}}
  def paste, do: {:error, {:executable_not_found, ["xclip", "xsel", "wl-paste"]}}
end

defmodule TodoMe.ClipboardFailureSpex do
  @moduledoc """
  A copy, cut or paste that the clipboard refuses says so on the status line.

  From QA B-119 (shift 20261014-064001): the text fields report a failed
  clipboard as `{:clipboard_error, op, reason}`, and every host swallowed
  it. With no clipboard tool installed, Ctrl+V did nothing and said
  nothing — the "paste that does nothing" B-001 began with.

  The clipboard adapter is swapped for one that always fails, and put back
  afterwards.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @no_clipboard TodoMe.ClipboardFailureSpex.NoClipboard

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    previous = Application.fetch_env(:scenic_widget_contrib, :clipboard_adapter)
    Application.put_env(:scenic_widget_contrib, :clipboard_adapter, @no_clipboard)

    on_exit(fn ->
      case previous do
        {:ok, adapter} -> Application.put_env(:scenic_widget_contrib, :clipboard_adapter, adapter)
        :error -> Application.delete_env(:scenic_widget_contrib, :clipboard_adapter)
      end
    end)

    :ok
  end

  defp error_status?(word) do
    AppReset.wait_for_view(fn view ->
      match?(%{severity: :error, text: text} when is_binary(text), view.status_message) and
        String.contains?(view.status_message.text, word)
    end)
  end

  defp status, do: inspect(AppReset.view().status_message)

  spex "Clipboard failure",
    description: "a refused copy, cut or paste is reported, and loses nothing",
    tags: [:clipboard] do
    scenario "a paste refused in the New TODO title" do
      given_ "the dialog open with a title typed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.type("Typed before the paste")
        {:ok, context}
      end

      when_ "Ctrl+V finds no clipboard", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the status line says the paste failed, and the title still creates", context do
        assert error_status?("paste"), "the status line is #{status()}"
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Typed before the paste"))
               end)

        {:ok, context}
      end
    end

    scenario "a paste refused in the search bar" do
      given_ "the search bar focused", context do
        AppReset.reset_view!()
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        {:ok, context}
      end

      when_ "Ctrl+V finds no clipboard", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the status line says the paste failed", context do
        assert error_status?("paste"), "the status line is #{status()}"
        {:ok, context}
      end
    end

    scenario "a copy and a cut refused in the details editor" do
      given_ "a TODO open in the editor, its title selected", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_a, [:ctrl])
        Process.sleep(100)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "Ctrl+C finds no clipboard", context do
        Keyboard.chord(:key_c, [:ctrl])
        {:ok, context}
      end

      then_ "the status line says the copy failed", context do
        assert error_status?("copy"), "the status line is #{status()}"
        {:ok, context}
      end

      when_ "Ctrl+X finds no clipboard, then Ctrl+S", context do
        Keyboard.chord(:key_x, [:ctrl])
        assert error_status?("cut"), "the status line is #{status()}"
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the title was not cut: storage keeps it", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        assert todo.title == "Read Widgex guide", "the title is #{inspect(todo.title)}"
        {:ok, context}
      end
    end
  end
end
