defmodule TodoMe.PasteSpex do
  @moduledoc """
  Ctrl+V pastes the clipboard into a text field.

  From QA B-001 (setup, 2026-10-13): "copy paste isn't working, even though
  it works in quillex". The pinned contrib's clipboard adapter only knew
  `xclip`; the Q-001 pin bump brought one that prefers wl-clipboard under
  Wayland and falls back to xclip/xsel.

  The clipboard is set through the same adapter the text fields paste from,
  so this runs on whatever display the spex run on. Whatever was on that
  clipboard before is put back afterwards.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Pasted from the clipboard"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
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

  # xclip owns the selection only after it has read all of stdin, which can be
  # after `copy/1` returns; a Ctrl+V straight after would find no owner. Wait
  # until the clipboard really holds the text.
  defp copy!(text) do
    clipboard = ScenicWidgets.Clipboard.adapter()
    :ok = clipboard.copy(text)

    assert Enum.any?(1..40, fn _ ->
             clipboard.paste() == {:ok, text} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(text)}"
  end

  spex "Paste", description: "Ctrl+V pastes into the New TODO fields", tags: [:clipboard] do
    scenario "a title and a description pasted into the New TODO dialog" do
      given_ "the dialog open, and a title on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!(@title)
        {:ok, context}
      end

      when_ "Ctrl+V in the title, then a description pasted after Tab", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        copy!("pasted notes")
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "Create writes both pasted texts", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and &1.data == "pasted notes"))
               end),
               "no TODO #{inspect(@title)} with the pasted description: " <>
                 inspect(Enum.map(AppReset.todos().all, &{&1.title, &1.data}))

        {:ok, context}
      end
    end

    # QA B-148: the dialog deleted every tab to undo the one a held Tab key
    # types, so a pasted tab glued the words either side of it together.
    scenario "a pasted tab separates words in the title and the description" do
      given_ "the dialog open, and a tabbed title on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!("Tabbed\ttitle")
        {:ok, context}
      end

      when_ "both are pasted, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        copy!("col one\tcol two")
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "each tab is a space, not nothing", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Tabbed"))
               end)

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Tabbed"))
        assert todo.title == "Tabbed title", "title stored as #{inspect(todo.title)}"
        assert todo.data == "col one col two", "description stored as #{inspect(todo.data)}"
        {:ok, context}
      end
    end

    # QA B-443: other control characters (ESC, BEL, DEL…) were stored and
    # drawn as boxes, and a pasted \r\n or lone \r drew a description's
    # lines over each other.
    scenario "pasted control characters go, and any line break is a newline" do
      given_ "the dialog open, and a title with control characters on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!("Ring \athe\e bell\d")
        {:ok, context}
      end

      when_ "it is pasted, then a CRLF description after Tab, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        copy!("one\r\ntwo\rthree\x01\vfour")
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the controls are gone and each line break is one newline", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Ring"))
               end)

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Ring"))
        assert todo.title == "Ring the bell", "title stored as #{inspect(todo.title)}"
        assert todo.data == "one\ntwo\nthree\nfour", "description stored as #{inspect(todo.data)}"
        {:ok, context}
      end
    end

    scenario "a CRLF pasted mid-description in the details editor" do
      given_ "a TODO's description in the editor, the caret at its start", context do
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
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.chord(:key_home)
        copy!("one\r\ntwo\e ")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "it is pasted, a letter typed, then Ctrl+S", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S did not save"
        {:ok, context}
      end

      then_ "one newline, no ESC, and the caret stayed after the paste", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.data =~ "two"))
               end),
               "the pasted text never reached the description"

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))

        assert todo.data == "one\ntwo Zdrive the UI, assert the store",
               "description stored as #{inspect(todo.data)}"

        {:ok, context}
      end
    end

    # QA B-443: the pane's "+ blocked by…" picker kept a pasted ESC, so the
    # query matched nothing.
    scenario "a control character pasted into \"+ blocked by…\" goes" do
      given_ "\"Fix the leaking tap\" open, its blocked-by field focused", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?("Fix the leaking tap")
        Process.sleep(300)
        AppReset.click_todo!("Fix the leaking tap")
        uuid = AppReset.todo!("Fix the leaking tap").uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        copy!("cob\ealt")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the query is pasted, then Enter", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "it matched \"cobalt\", and the link is stored", context do
        blocker = AppReset.todo!("Plan the cobalt expedition").uuid

        linked? = fn todos ->
          case Enum.find(todos.all, &(&1.uuid == context.uuid)) do
            %{links: links} when is_list(links) ->
              Enum.any?(links, &(to_string(&1.kind) == "blocked_by" and &1.uuid == blocker))

            _none ->
              false
          end
        end

        assert AppReset.wait_for_todos(linked?), "Enter linked nothing: the query matched no TODO"
        {:ok, context}
      end
    end

    # QA B-442: the details editor kept a pasted tab, so the title stored
    # one and every view drew it as an empty box. It is a space there too.
    scenario "a pasted tab separates words in the details editor's title" do
      given_ "a TODO open in the editor, and a tabbed suffix on the clipboard", context do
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
        Keyboard.chord(:key_end)
        copy!(" one\ttwo")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "it is pasted at the title's end, then Ctrl+S", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S did not save"
        {:ok, context}
      end

      then_ "the tab is a space, as in the New TODO dialog", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.title =~ "two"))
               end),
               "the pasted text never reached the title"

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        assert todo.title == "Write TodoMe spex one two", "title stored as #{inspect(todo.title)}"
        {:ok, context}
      end

      when_ "the editor reopens, and a tabbed pair is pasted mid-description, then a letter typed",
            context do
        Process.sleep(300)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not reopen the editor"
        Process.sleep(400)
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        # The caret starts at the end; Home puts it before "drive".
        Keyboard.chord(:key_home)
        copy!("col\tcol ")
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S did not save"
        {:ok, context}
      end

      then_ "the tab is a space there too, and the caret stayed after the paste", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.data =~ "col"))
               end),
               "the pasted text never reached the description"

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))

        assert todo.data == "col col Zdrive the UI, assert the store",
               "description stored as #{inspect(todo.data)}"

        {:ok, context}
      end

      when_ "a tabbed title is pasted into \"+ add a subtask…\" and Entered", context do
        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        AppReset.click_element_at!(:subtask_field)
        Process.sleep(300)
        copy!("Sub\ttabbed")
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask's title has a space, not a tab", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Sub"))
               end),
               "no subtask was added"

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Sub"))
        assert todo.title == "Sub tabbed", "subtask stored as #{inspect(todo.title)}"
        {:ok, context}
      end
    end

    # QA B-071: the title is one line, so a pasted newline must not reach it.
    scenario "two lines pasted into the one-line title" do
      given_ "the dialog open, and two lines on the clipboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!("Two lines\npasted as one")
        {:ok, context}
      end

      when_ "Ctrl+V in the title, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the stored title is one line", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Two lines pasted as one"))
               end),
               "no one-line title: " <> inspect(Enum.map(AppReset.todos().all, & &1.title))

        {:ok, context}
      end
    end

    # A label kept the newline: a two-line chip, cut off on the card, that
    # no `tag:` query could name (QA B-113).
    scenario "two lines pasted into the Tags field" do
      given_ "the dialog open with a title, the Tags field focused, two lines on the clipboard",
             context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.type("Pasted label")
        Keyboard.chord(:key_tab)
        Keyboard.chord(:key_tab)
        copy!("two\nlines")
        {:ok, context}
      end

      when_ "Ctrl+V and Enter in the Tags field, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the stored label is one line", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Pasted label"))
               end)

        todo = Enum.find(AppReset.todos().all, &(&1.title == "Pasted label"))
        assert "two lines" in todo.tags, "the labels are #{inspect(todo.tags)}"
        {:ok, context}
      end
    end

    # The search bar kept the newline: its two lines overprinted each other,
    # and so did the empty-list message under them (QA B-112).
    scenario "two lines pasted into the search bar" do
      given_ "the search bar focused, and two lines on the clipboard", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        copy!("Water the\nplants")
        {:ok, context}
      end

      when_ "Ctrl+V in the search bar", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the search is one line, and finds the TODO", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "Water the plants" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Water the plants"]
        {:ok, context}
      end

      when_ "Home, then a typed character", context do
        Keyboard.chord(:key_home)
        Keyboard.type("x")
        {:ok, context}
      end

      then_ "the field itself holds the one line: the x lands at its start", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "xWater the plants" end),
               "the search is #{inspect(AppReset.todos().search)}"

        TodoStore.set_search("")
        {:ok, context}
      end
    end

    # QA B-444: a pasted ESC stayed in the bar, drawn as a box, and the
    # query matched nothing.
    scenario "a control character pasted into the search bar goes" do
      given_ "the search bar focused, and a query with an ESC on the clipboard", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        copy!("cob\ealt")
        {:ok, context}
      end

      when_ "Ctrl+V in the search bar", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the search is \"cobalt\", and finds the TODO", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert Enum.map(AppReset.todos().visible, & &1.title) == ["Plan the cobalt expedition"]
        {:ok, context}
      end

      when_ "Home, then a typed character", context do
        Keyboard.chord(:key_home)
        Keyboard.type("x")
        {:ok, context}
      end

      then_ "the field itself holds the clean text: the x lands at its start", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "xcobalt" end),
               "the search is #{inspect(AppReset.todos().search)}"

        TodoStore.set_search("")
        {:ok, context}
      end
    end
  end
end
