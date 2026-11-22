defmodule TodoMe.HelpAndResizeSpex do
  @moduledoc """
  The help overlay lists what the keymap can actually do, and the layout
  survives a window resize.

  QA B-011 (the user, U-002): "pressing the key `?` should basically never
  bring up help btw - it should be available as a dropdown in the menubar".
  Help is reached from its own menubar menu, and `?` is pressed with a real
  keyboard's press, codepoint and release to prove it does nothing.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # A failed assert stops before the scenario's own restore, and the window
  # would stay small for every later file (QA B-416).
  setup do
    on_exit(fn -> ViewportResizer.resize(1680, 1005) end)
    :ok
  end

  spex "Help and resize", description: "documentation and geometry", tags: [:help, :resize] do
    scenario "the help overlay" do
      when_ "? is pressed on the list", context do
        AppReset.reset_view!()
        Keyboard.chord(:key_slash, [:shift])
        Process.sleep(800)
        {:ok, context}
      end

      then_ "nothing opens" do
        view = AppReset.view()
        assert view.dialog == nil, "? opened #{inspect(view.dialog)}"
        :ok
      end

      when_ "the one menu is opened and Keyboard shortcuts chosen", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        Process.sleep(400)
        {x, y} = AppReset.element_point!({:main_menu_row, :help})
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the overlay is up" do
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end)
        assert AppReset.wait_for_text?("Keyboard shortcuts")
        :ok
      end

      then_ "the commands a user needs are listed with their keys" do
        # Named literally rather than read from the command table: a spex that
        # renders the same source it asserts against proves nothing. That the
        # table and the overlay agree is checked by the unit test in
        # test/gui/keymap_test.exs; this checks the overlay reaches the screen.
        for label <- [
              "Next TODO",
              "Open TODO",
              "Complete / reopen",
              "New TODO",
              "Search",
              "List / Kanban",
              "Delete TODO",
              "Keyboard shortcuts"
            ] do
          assert AppReset.wait_for_text?(label), "the help overlay does not mention #{label}"
        end

        for shortcut <- ["j / down", "enter", "space", "tab", "esc"] do
          assert AppReset.wait_for_text?(shortcut), "the help overlay does not show #{shortcut}"
        end

        :ok
      end

      when_ "escape is pressed", context do
        Probes.send_keys("escape", [])
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the overlay is gone" do
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        assert AppReset.wait_for_no_text?("Keyboard shortcuts")
        :ok
      end
    end

    scenario "resizing the window" do
      when_ "the viewport is made narrower", context do
        original = ViewportResizer.viewport_size()
        ViewportResizer.resize(1200, 800)
        Process.sleep(900)
        {:ok, Map.put(context, :original, original)}
      end

      then_ "the app still renders its list and chrome" do
        assert AppReset.wait_for_text?("+ New TODO")
        assert AppReset.wait_for_text?("Water the plants")
        # The status bar is anchored to the bottom edge, so seeing it means
        # the layout followed the new height rather than staying put.
        assert AppReset.wait_for_text?("TODOs")
        :ok
      end

      when_ "the viewport is restored", context do
        case context.original do
          {width, height} -> ViewportResizer.resize(width, height)
          _unknown -> ViewportResizer.resize(1680, 1005)
        end

        Process.sleep(900)
        {:ok, context}
      end

      then_ "everything is still there" do
        assert AppReset.wait_for_text?("+ New TODO")
        :ok
      end
    end
  end
end
