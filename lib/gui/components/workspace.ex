defmodule TodoMe.GUI.Components.Workspace do
  @moduledoc """
  The whole of TodoMe as one component, for a host that owns the window.

  It is the standalone window's root scene (`TodoMe.GUI.RootScene`) run as a
  child of the host's scene: the tools bar (search, filters, list / board /
  calendar), the main pane, the details pane, the status bar, the dialogs and
  the keymap, drawing inside the frame it is given. Standalone TodoMe and a
  host such as Merlinex therefore run the same code, and a change to TodoMe
  reaches both.

      Graph.add(graph, TodoMe.GUI.Components.Workspace, %{frame: frame},
        id: :todo_me)

  The frame's pin places it; add it without a `translate:`. Re-adding it with
  a new frame resizes it (`handle_update/3`).

  The host's contract:

    * Start TodoMe headless (`config :todo_me, runtime_mode: :headless`), so
      its stores run on the host's memex and TodoMe opens no window of its own.
    * While the workspace is drawn it asks for every key, as the standalone
      root does, and acts on the ones TodoMe's keymap knows (single letters
      among them). The host leaves those alone while it is on screen, and
      passes `keys?: false` in the data while something of its own needs the
      keyboard (a dialog over the workspace); `keys?: true`, or no key, gives
      it back.
    * A host that takes the workspace off screen and adds it again later (a
      view switch) asks the running one for what its panes hold that the
      stores don't, with `GenServer.call(pid, :carry_out)` (an editor's
      unsaved draft, a list's scroll: the same carry a theme switch makes),
      and hands the term to the new one as a `{:carry_in, carried}` put, so
      the switch loses no typing.
    * Only one workspace at a time: the stores hold one view (mode, open TODO,
      dialog), so two would show the same thing and fight over focus.
  """

  use Scenic.Component, has_children: true

  alias TodoMe.GUI.RootScene

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}, keys?: keys?} = data) when is_boolean(keys?), do: {:ok, data}
  def validate(%{frame: %Widgex.Frame{}} = data) when not is_map_key(data, :keys?), do: {:ok, data}
  def validate(other), do: {:error, "Workspace needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  defdelegate init(scene, data, opts), to: RootScene

  @impl Scenic.Scene
  defdelegate handle_update(data, opts, scene), to: RootScene

  @impl Scenic.Scene
  defdelegate handle_input(input, context, scene), to: RootScene

  @impl Scenic.Scene
  defdelegate handle_event(event, from, scene), to: RootScene

  @impl GenServer
  defdelegate handle_info(message, scene), to: RootScene

  @impl GenServer
  defdelegate handle_call(request, from, scene), to: RootScene

  @impl Scenic.Scene
  defdelegate handle_put(message, scene), to: RootScene
end
