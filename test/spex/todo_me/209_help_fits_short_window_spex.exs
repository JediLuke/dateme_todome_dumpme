defmodule TodoMe.HelpFitsShortWindowSpex do
  @moduledoc """
  QA B-314: in a window too short for it, the Keyboard shortcuts panel ran
  off both edges. Its 22-px lines made it 572 px tall, so in a 500-px window
  the heading was cut at the top and "esc or click to close" was drawn
  below the window.

  The lines now close up to fit, so the panel, its heading and its close
  hint are all inside the window, and a click still closes it.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Png, Screenshot, ViewportResizer}

  @width 1000
  @height 500
  # Theme.color(:panel) at night, named literally: the spex can't see `GUI`.
  @panel_fill {38, 40, 51}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "Help fits a short window",
    description: "the shortcut panel closes up its lines to stay inside the window (QA B-314)",
    tags: [:help, :resize, :mouse, :qa_b314] do
    scenario "Keyboard shortcuts from the one menu in a 1000×500 window" do
      given_ "a 1000×500 window", context do
        AppReset.reset_view!()
        ViewportResizer.resize(@width, @height)
        Process.sleep(1_200)
        {:ok, context}
      end

      when_ "the one menu's Keyboard shortcuts is chosen", context do
        {x, y} = AppReset.element_point!(:main_menu_button)
        Probes.click(x, y)
        Process.sleep(400)
        {x, y} = AppReset.element_point!({:main_menu_row, :help})
        Probes.click(x, y)
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end)
        {:ok, context}
      end

      then_ "the panel's top and foot are inside the window", context do
        # The panel is drawn over the scrim in its own exact fill. Before the
        # fix it covered the window's top and bottom rows (y -36 to 536).
        {:ok, _} = Screenshot.take!("/tmp/spex209_help.png", 150)
        {width, _h, channels, pixels} = Png.decode!("/tmp/spex209_help.png")

        for y <- [2, @height - 3] do
          refute panel_fill?(pixels, width, channels, {div(@width, 2), y}),
                 "the Help panel covers the window's row y #{y}: it runs off the window " <>
                   "(heading cut, or \"esc or click to close\" below the edge)"
        end

        {:ok, context}
      end

      when_ "the panel is clicked", context do
        # A press within 500 ms of opening is a double-click's second (B-154).
        Process.sleep(600)
        Probes.click(div(@width, 2), div(@height, 2))
        {:ok, context}
      end

      then_ "the panel closes" do
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end),
               "a click on the panel did not close Help"

        :ok
      end
    end
  end

  defp panel_fill?(pixels, width, channels, {x, y}) do
    offset = (y * width + x) * channels
    <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
    {pr, pg, pb} = @panel_fill
    abs(r - pr) <= 3 and abs(g - pg) <= 3 and abs(b - pb) <= 3
  end
end
