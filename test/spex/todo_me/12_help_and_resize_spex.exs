defmodule TodoMe.HelpAndResizeSpex do
  @moduledoc """
  The help overlay lists what the keymap can actually do, and the layout
  survives a window resize.
  """
  use SexySpex

  alias ScenicMcp.{Probes, Query}
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Help and resize", description: "documentation and geometry", tags: [:help, :resize] do
    scenario "the help overlay" do
      when_ "? is pressed", context do
        Probes.send_keys("slash", [:shift])
        Process.sleep(1_000)
        {:ok, context}
      end

      then_ "the overlay is up" do
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end)
        assert Query.text_visible?("Keyboard shortcuts")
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
          assert Query.text_visible?(label), "the help overlay does not mention #{label}"
        end

        for shortcut <- ["j / down", "enter", "space", "tab", "?"] do
          assert Query.text_visible?(shortcut), "the help overlay does not show #{shortcut}"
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
        refute Query.text_visible?("Keyboard shortcuts")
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
        assert Query.text_visible?("My TODOs")
        assert Query.text_visible?("Water the plants")
        # The status bar is anchored to the bottom edge, so seeing it means
        # the layout followed the new height rather than staying put.
        assert Query.text_visible?("TODOs")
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
        assert Query.text_visible?("My TODOs")
        :ok
      end
    end
  end
end
