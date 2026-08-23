defmodule TodoMe.GUI.CoalescedRender do
  @moduledoc """
  One graph build per burst of state changes, for components that own child
  components.

  A component whose graph contains `DatePicker`, `TextField`, `LukesDropDown`
  or `Button` spawns a process per widget every time it builds. Build twice in
  quick succession and Scenic shuts down the first set — and if they had not
  finished initialising, logs

      Scene exited or crashed before it was done initializing.
      module: ScenicWidgets.DatePicker, reason: :shutdown

  Opening a TODO did exactly that. The view snapshot told `TodoDetailsPane` a
  TODO was selected, so it rebuilt with a fresh set of widgets; the root, told
  the same thing, recomputed its frames — the details pane goes from zero width
  to half — and sent `{:update_frame, _}`, so the pane rebuilt again
  milliseconds later and killed the widgets from the first build. Neither
  trigger is wrong on its own, and their order is not guaranteed, so neither
  can be the one to give way.

  `rerender/2` therefore does not build. It records the new state and posts
  `:render_now` to itself, once. Both triggers in a burst land before that
  message is served, the second finds a render already queued, and one build
  happens — from the final state, which is the only state anyone wanted drawn.

  This is deliberately not a debounce: no timer, no delay. The render happens
  on the next pass through the mailbox, so a spex that acts and then asserts
  still sees the result within its settle window.

  The component keeps its own `handle_info(:render_now, _)` clause, grouped
  with its other clauses, rather than having one injected here — Elixir wants
  clauses of a function together, and a reader looking for what this component
  answers should find all of it in one place:

      def handle_info(:render_now, scene), do: {:noreply, render_now(scene)}

  Components that own no child components (`TodoListPane`, `KanbanPane`,
  `StatusBar`) build pure primitives, where a rebuild costs nothing but time.
  They do not need this and do not use it.

  `NewTodoDialog` and `ConfirmDelete` do own widgets, but nothing gives them
  two triggers for one change: the root sends them its own frame, which does
  not move when a dialog opens. They can still lose a widget to an
  open-then-close inside one initialisation, which is rarer and not what this
  fixes; if that shows up, they belong here too.
  """

  defmacro __using__(_opts) do
    quote location: :keep do
      @doc false
      def rerender(scene, state) do
        if scene.assigns[:render_queued?] do
          Scenic.Scene.assign(scene, state: state)
        else
          send(self(), :render_now)

          scene
          |> Scenic.Scene.assign(state: state)
          |> Scenic.Scene.assign(render_queued?: true)
        end
      end

      @doc false
      def render_now(scene) do
        graph = render(scene.assigns.state)

        scene
        |> Scenic.Scene.assign(graph: graph)
        |> Scenic.Scene.assign(render_queued?: false)
        |> Scenic.Scene.push_graph(graph)
      end

    end
  end
end
