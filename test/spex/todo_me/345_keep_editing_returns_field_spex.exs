defmodule TodoMe.KeepEditingReturnsFieldSpex do
  @moduledoc """
  Keep editing on "Quit TodoMe?" gives the keyboard back to the pane's field
  you were typing in (QA F-025, T-93).

  With a half-typed subtask and a "+ blocked by…" query being typed, the ×
  asked, and Keep editing handed the keyboard to the subtask field by a
  fixed order, not to the query: the next letters went into the subtask and
  Enter stored it. The field that had the keyboard when the question opened
  takes it back, if it still holds text and is drawn.

  The × is the real one (`qa/lib/xclose.py`, as spex 338 and 339), and the
  app's quit is pointed at `record_quit/1` for the run, so a quit is counted.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Write TodoMe spex"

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
      AppReset.reset!()
    end)

    :ok
  end

  defp close_window! do
    display = System.get_env("DISPLAY") || flunk("no DISPLAY: the real × can't be sent")

    {out, status} =
      System.cmd("python3", ["-I", "qa/lib/xclose.py", display, "TodoMe (test)"],
        stderr_to_stdout: true
      )

    assert status == 0, "xclose failed: #{out}"
    Process.sleep(400)
  end

  spex "Keep editing gives the keyboard back to the field you were in",
    description: "a half-typed subtask and a blocked-by query: Keep editing returns to the query",
    tags: [:shell, :close, :details] do
    scenario "typing in + blocked by… with a subtask half-typed, the × asks, Esc" do
      given_ "a half-typed subtask, then a blocked-by query being typed", context do
        AppReset.reset_view!()
        Application.put_env(:todo_me, :spex_quits, [])
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(400)
        AppReset.focus_field!(:subtask_field)
        Keyboard.type("half a subtask")
        assert AppReset.wait_for_view(& &1.pane_unsaved?), "the half-typed subtask isn't unsaved"
        AppReset.focus_field!(:blocker_pick_field)
        Keyboard.type("Wat")

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the blocked-by query doesn't have the keyboard: #{inspect(AppReset.view().focus)}"

        {:ok, context}
      end

      when_ "the window's × asks, and Esc keeps editing", context do
        close_window!()

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_quit)),
               "the × didn't ask: #{inspect(AppReset.view().dialog)}"

        assert AppReset.wait_for_text?("Quit TodoMe?"), "the question is not drawn"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc didn't answer the question"
        {:ok, context}
      end

      then_ "the blocked-by query has the keyboard back, and nothing quit", context do
        assert AppReset.wait_for_view(&(&1.focus in [:blocker_pick, :subtask])),
               "no pane field got the keyboard back: #{inspect(AppReset.view().focus)}"

        Process.sleep(600)
        focus = AppReset.view().focus

        assert focus == :blocker_pick,
               "Keep editing gave the keyboard to #{inspect(focus)}, not the blocked-by query"

        assert quits() == []
        Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end
  end
end
