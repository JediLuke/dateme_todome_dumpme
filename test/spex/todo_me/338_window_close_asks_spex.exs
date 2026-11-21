defmodule TodoMe.WindowCloseAsksSpex do
  @moduledoc """
  The window's × asks before it throws away text nobody saved.

  From QA B-434 and T-45 (QA 054401 lost a title edit to it at dd42c32),
  and Luke's answer to old Q-075: with something unsaved the × is held and
  "Quit TodoMe?" asks, with Keep editing (Enter, Esc) and Quit anyway; a
  second × while it asks quits; with nothing unsaved the × quits at once.
  Closing saves nothing.

  The close is the real one: `qa/lib/xclose.py` sends the window the
  WM_DELETE_WINDOW a window manager's × sends, on this run's display. The
  spex runs inside the app's own BEAM, so the app's quit is pointed at
  `record_quit/1` for the run (`:todo_me, :quit`), which counts it instead
  of stopping the system.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Write TodoMe spex"
  @edit " EDITED-338"

  @doc "The app's quit, for this run: counted, not done."
  def record_quit(status) do
    Application.put_env(:todo_me, :spex_quits, quits() ++ [status])
    :ok
  end

  defp quits, do: Application.get_env(:todo_me, :spex_quits, [])

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    Application.put_env(:todo_me, :quit, {__MODULE__, :record_quit})
    Application.put_env(:todo_me, :spex_quits, [])
    AppReset.reset!()

    on_exit(fn ->
      Application.delete_env(:todo_me, :quit)
      Application.delete_env(:todo_me, :spex_quits)
    end)

    :ok
  end

  # The window manager's ×, on the display this run draws to.
  defp close_window! do
    display = System.get_env("DISPLAY") || flunk("no DISPLAY: the real × can't be sent")

    {out, status} =
      System.cmd("python3", ["-I", "qa/lib/xclose.py", display, "TodoMe (test)"],
        stderr_to_stdout: true
      )

    assert status == 0, "xclose failed: #{out}"
    Process.sleep(400)
  end

  defp quit_count_becomes?(n) do
    Enum.any?(1..40, fn _ ->
      quits() |> length() == n or (Process.sleep(50) && false)
    end)
  end

  defp stored_title(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid)).title

  defp open_editor_with_edit! do
    AppReset.reset_view!()
    todo = AppReset.todo!(@title)
    AppReset.click_todo!(@title)
    Process.sleep(600)
    Keyboard.type("e")
    assert AppReset.wait_for_view(& &1.editing?), "the editor did not open"
    Process.sleep(500)
    AppReset.focus_field!(:title_editor)
    Keyboard.chord(:key_end)
    Keyboard.type(@edit)
    assert AppReset.wait_for_view(& &1.pane_unsaved?), "the pane never reported the edit unsaved"
    todo.uuid
  end

  defp asks! do
    assert AppReset.wait_for_view(&(&1.dialog == :confirm_quit)),
           "the × didn't ask: #{inspect(AppReset.view().dialog)}"

    assert AppReset.wait_for_text?("Quit TodoMe?"), "the question is not drawn"
  end

  spex "The window's × asks before it throws away unsaved text",
    description: "Keep editing, Quit anyway, a second ×, and nothing unsaved",
    tags: [:shell, :edit, :close] do
    scenario "with nothing unsaved the × quits at once" do
      when_ "the list is showing and the window is closed", context do
        AppReset.reset_view!()
        Application.put_env(:todo_me, :spex_quits, [])
        close_window!()
        {:ok, context}
      end

      then_ "the app quit, and asked nothing", context do
        assert quit_count_becomes?(1), "the × didn't quit: #{inspect(quits())}"
        assert AppReset.view().dialog == nil
        {:ok, context}
      end
    end

    scenario "an edit in the details editor: Keep editing keeps it, in its field" do
      given_ "the editor holds an unsaved title edit", context do
        Application.put_env(:todo_me, :spex_quits, [])
        {:ok, Map.put(context, :uuid, open_editor_with_edit!())}
      end

      when_ "the window is closed and Keep editing is pressed", context do
        close_window!()
        asks!()
        assert quits() == [], "it quit with an edit unsaved"

        assert AppReset.wait_for_text_matching?(
                 ~r/Your edit to "Write TodoMe spex" isn't saved\./
               )

        AppReset.press_element!(:confirm_quit_keep)
        {:ok, context}
      end

      then_ "the editor is back with the edit, and typing reaches it", context do
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the question stayed up"
        view = AppReset.view()
        assert view.editing? and view.pane_unsaved?, "the edit went: #{inspect(view)}"
        assert view.focus == :details, "the keyboard went to #{inspect(view.focus)}"
        Keyboard.type("Z")
        Process.sleep(300)
        AppReset.press_element!(:save_todo)

        assert AppReset.wait_for_todos(fn _ ->
                 stored_title(context.uuid) == @title <> @edit <> "Z"
               end),
               "the kept edit didn't save: #{inspect(stored_title(context.uuid))}"

        assert quits() == []
        {:ok, context}
      end
    end

    scenario "Enter keeps editing too, and Quit anyway quits saving nothing" do
      given_ "the editor holds an unsaved edit and the × asked", context do
        AppReset.reset!()
        Application.put_env(:todo_me, :spex_quits, [])
        uuid = open_editor_with_edit!()
        close_window!()
        asks!()
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Enter is pressed, the × asks again, and Quit anyway is pressed", context do
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_view(&(&1.dialog == nil and &1.editing?)),
               "Enter didn't keep editing"

        close_window!()
        asks!()
        AppReset.press_element!(:confirm_quit_quit)
        {:ok, context}
      end

      then_ "it quit once, and the stored title is as it was", context do
        assert quit_count_becomes?(1), "Quit anyway didn't quit: #{inspect(quits())}"
        Process.sleep(300)
        assert stored_title(context.uuid) == @title
        {:ok, context}
      end
    end

    scenario "a second × while it asks quits; Esc keeps editing" do
      given_ "the editor holds an unsaved edit and the × asked", context do
        AppReset.reset!()
        Application.put_env(:todo_me, :spex_quits, [])
        uuid = open_editor_with_edit!()
        close_window!()
        asks!()
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "Esc is pressed, the × asks again, and the window is closed again", context do
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(&(&1.dialog == nil and &1.pane_unsaved?)),
               "Esc didn't keep editing"

        assert quits() == []
        close_window!()
        asks!()
        close_window!()
        {:ok, context}
      end

      then_ "it quit, and saved nothing", context do
        assert quit_count_becomes?(1), "the second × didn't quit: #{inspect(quits())}"
        assert stored_title(context.uuid) == @title
        {:ok, context}
      end
    end

    scenario "a half-typed subtask asks too, and Keep editing gives it back" do
      given_ "a subtask is half-typed under the open TODO", context do
        AppReset.reset!()
        Application.put_env(:todo_me, :spex_quits, [])
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(300)
        AppReset.focus_field!(:subtask_field)
        Keyboard.type("half a subtask")
        assert AppReset.wait_for_view(& &1.pane_unsaved?), "the half-typed subtask isn't unsaved"
        {:ok, context}
      end

      when_ "the window is closed and Keep editing is pressed", context do
        close_window!()
        asks!()
        AppReset.press_element!(:confirm_quit_keep)
        {:ok, context}
      end

      then_ "the subtask field has the keyboard and its text; Enter files it", context do
        assert AppReset.wait_for_view(&(&1.dialog == nil and &1.focus == :subtask)),
               "the keyboard went to #{inspect(AppReset.view().focus)}"

        Keyboard.type(" kept")
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(
                 &Enum.any?(&1.all, fn t -> t.title == "half a subtask kept" end)
               ),
               "the kept subtask didn't file"

        assert quits() == []
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
