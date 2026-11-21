defmodule TodoMe.GUI.RenderizerTest do
  @moduledoc """
  The rebuild discipline, pinned at the only place it is decided.

  `ARCHITECTURE.md` splits every render into two categories: the layer set
  changed, so delete the stack and rebuild it bottom-to-top; or only the
  geometry changed, so every layer survives and is told its new frame. Pass 1
  rebuilt on *every* snapshot and paid for it with a dialog that leaked a copy
  per keystroke and components killed mid-initialisation.

  Whether a component's process actually survived is a consequence of
  `layer_set/1` and `frames/1`, both pure, so the rule is tested here rather
  than by inspecting PIDs through a live viewport. The spex stay product
  tests and never learn what a layer is.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.RootScene.Renderizer

  @view %{
    mode: :list,
    selected_uuid: nil,
    editing?: false,
    focus: :list,
    dialog: nil,
    status_message: nil
  }

  defp frame(width \\ 1200, height \\ 800),
    do: Widgex.Frame.new(%{pin: {0, 0}, size: {width, height}})

  defp state(view_overrides \\ %{}, frame \\ frame()),
    do: %{frame: frame, view: Map.merge(@view, view_overrides)}

  describe "layer_set/1 — what forces a full rebuild" do
    test "only the view mode is in it" do
      assert Renderizer.layer_set(state()) == {:list}
      assert Renderizer.layer_set(state(%{mode: :kanban})) == {:kanban}
      assert Renderizer.layer_set(state(%{mode: :calendar})) == {:calendar}
    end

    test "switching mode changes it, because the main pane is a different component" do
      sets =
        for mode <- [:list, :kanban, :calendar],
            do: Renderizer.layer_set(state(%{mode: mode}))

      assert sets == Enum.uniq(sets)
    end

    # Each of these was a rebuild in pass 1. A rebuild here destroys the
    # component the user is currently interacting with — the dialog they are
    # typing into, the details pane holding their unsaved edit draft.
    test "opening a dialog does not change it" do
      for dialog <- [:new_todo, :help, :confirm_delete] do
        assert Renderizer.layer_set(state(%{dialog: dialog})) == Renderizer.layer_set(state()),
               "opening the #{dialog} dialog forced a rebuild"
      end
    end

    test "selecting a TODO does not change it" do
      assert Renderizer.layer_set(state(%{selected_uuid: "abc-123"})) ==
               Renderizer.layer_set(state())
    end

    test "editing, focus and status messages do not change it" do
      assert Renderizer.layer_set(state(%{editing?: true})) == Renderizer.layer_set(state())
      assert Renderizer.layer_set(state(%{focus: :details})) == Renderizer.layer_set(state())

      assert Renderizer.layer_set(state(%{status_message: %{text: "saved", severity: :info}})) ==
               Renderizer.layer_set(state())
    end

    test "resizing does not change it" do
      assert Renderizer.layer_set(state(%{}, frame(640, 480))) == Renderizer.layer_set(state())
    end
  end

  describe "frames/1 — what forces a reframe" do
    test "resizing changes them" do
      refute Renderizer.frames(state()) == Renderizer.frames(state(%{}, frame(640, 480)))
    end

    test "selecting a TODO changes them, because the details pane takes half the width" do
      full = Renderizer.frames(state())
      split = Renderizer.frames(state(%{selected_uuid: "abc-123"}))

      refute full == split
      assert full.main.size.width == 1200
      assert split.main.size.width == 600
      assert split.details.size.width == 600
    end

    test "with nothing selected the details pane is zero-width, not absent" do
      frames = Renderizer.frames(state())

      assert frames.details.size.width == 0
      assert frames.details.size.height > 0
    end

    test "chrome heights are taken out of the content, not overlaid on it" do
      f = Renderizer.frames(state())

      assert f.tools.size.height > 0
      assert f.status.size.height > 0

      assert f.main.size.height == 800 - f.tools.size.height - f.status.size.height
    end

    test "the band is the window's top: no title bar above it (T-95 part 2, shell spec §2)" do
      f = Renderizer.frames(state())

      refute Map.has_key?(f, :title)
      assert f.tools.pin.y == 0
      assert f.main.pin.y == f.tools.size.height
    end

    test "a viewport too short for the chrome clamps the content rather than going negative" do
      f = Renderizer.frames(state(%{}, frame(1200, 10)))

      assert f.main.size.height == 0
      assert f.details.size.height == 0
    end

    # These are the ones that must reach no layer at all: the components
    # subscribe to the stores themselves and update in place.
    test "opening a dialog does not change them" do
      for dialog <- [:new_todo, :help, :confirm_delete] do
        assert Renderizer.frames(state(%{dialog: dialog})) == Renderizer.frames(state()),
               "opening the #{dialog} dialog moved a layer"
      end
    end

    test "editing, focus and status messages do not change them" do
      assert Renderizer.frames(state(%{editing?: true})) == Renderizer.frames(state())
      assert Renderizer.frames(state(%{focus: :details})) == Renderizer.frames(state())

      assert Renderizer.frames(state(%{status_message: %{text: "saved", severity: :info}})) ==
               Renderizer.frames(state())
    end

    test "the layer set and the frames are independent questions" do
      # Switching mode rebuilds, but it must not also move anything: a rebuild
      # that changed geometry would mask a reframe bug behind it.
      assert Renderizer.frames(state(%{mode: :kanban})) == Renderizer.frames(state())
    end
  end

  describe "render/4 — the third branch" do
    test "returns the graph untouched when neither the layer set nor the frames changed" do
      graph = Scenic.Graph.build()
      current = state()

      # `scene` is never reached on this branch; passing nil proves it.
      assert Renderizer.render(graph, nil, current, current) == graph
    end

    test "a status message alone touches nothing" do
      graph = Scenic.Graph.build()
      before = state()
      later = state(%{status_message: %{text: "1 TODO completed", severity: :info}})

      assert Renderizer.render(graph, nil, before, later) == graph
    end

    test "moving focus or starting an edit touches nothing" do
      graph = Scenic.Graph.build()
      before = state()

      assert Renderizer.render(graph, nil, before, state(%{focus: :details})) == graph
      assert Renderizer.render(graph, nil, before, state(%{editing?: true})) == graph
    end
  end
end
