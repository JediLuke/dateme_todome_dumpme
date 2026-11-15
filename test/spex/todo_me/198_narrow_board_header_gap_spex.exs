defmodule TodoMe.NarrowBoardHeaderGapSpex do
  @moduledoc """
  A board column's header cut short reads "In…  1", with no gap before the
  "…".

  From QA B-300 (shift 20261016-230001): in an 800×500 window with the
  details pane open the columns are about 80 px wide, and "In progress" cut
  just after its space read "In …  1". B-241 closed that gap on every other
  shortened label; the board's header was the one it missed. Opened by the
  keyboard (Tab, `j`, Enter); asserted against the drawn header text, since
  the cut is purely visual.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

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

  spex "A narrow board's headers", tags: [:kanban, :resize] do
    scenario "the pane open on the board in an 800×500 window" do
      given_ "the board, the window at 800×500, a card open in the pane", context do
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        ViewportResizer.resize(800, 500)
        Process.sleep(800)
        Keyboard.type("j")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        assert AppReset.wait_for_view(fn view -> is_binary(view.selected_uuid) end)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "In progress's header is cut with no gap before its \"…\"" do
        assert AppReset.wait_for_text_matching?(~r/^In…  \d+$/),
               "no \"In…  N\" header: #{inspect(headers())}"

        refute Enum.any?(headers(), &(&1 =~ ~r/\s…  \d+$/)),
               "a header has a gap before its \"…\": #{inspect(headers())}"

        :ok
      end
    end
  end

  defp headers,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/…  \d+$/))
end
