defmodule TodoMe.GUI.CloseGuard do
  @moduledoc """
  What the window's × does (QA B-434, Luke's answer to old Q-075).

  The local driver calls `on_close/1` in its own process when the window
  manager asks the window to close. With nothing unsaved it quits at once,
  as it always did. With unsaved text (the details editor holding an edit,
  or a half-typed "+ add a subtask…": the pane's `pane_unsaved?`; or a New
  TODO draft with text in it, shown or parked: `new_todo_unsaved?`) it holds
  the close and asks "Quit TodoMe?" (`ConfirmQuit`). A second × while that
  question is up quits, so the window can always be shut. Nothing is saved
  or created by closing.

  The text itself stays in its component; only the flag reaches the store,
  and this reads the store's retained snapshot.

  Quitting is `System.stop/1` unless the application environment names
  another `{module, function}` under `:quit` (taking the stop status): the
  spex run inside the app's own BEAM and record the quit instead.
  """

  alias TodoMe.RadixCache.ViewStore

  @doc "The driver's `on_close` callback: `:defer` holds the window open."
  def on_close(reason) do
    view = ViewStore.get_state() || %{}

    cond do
      Map.get(view, :dialog) == :confirm_quit -> quit(reason)
      unsaved?(view) -> ask()
      true -> quit(reason)
    end
  end

  @doc "Whether quitting now would throw away text nobody saved."
  def unsaved?(view),
    do: Map.get(view, :pane_unsaved?, false) or Map.get(view, :new_todo_unsaved?, false)

  @doc "Quits the app (\"Quit anyway\", or a × with nothing unsaved)."
  def quit(status \\ 0) do
    {module, fun} = Application.get_env(:todo_me, :quit, {System, :stop})
    apply(module, fun, [status])
    :defer
  end

  defp ask do
    ViewStore.ask_quit()
    :defer
  end
end
