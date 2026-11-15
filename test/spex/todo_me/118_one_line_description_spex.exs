defmodule TodoMe.OneLineDescriptionSpex do
  @moduledoc """
  A details pane with room for one line of description shows that line,
  with the count of the rest after it, rather than the count alone.

  From QA B-207 (shift 20261015-114001): at 800×500 Water the plants'
  description box read only "+ 2 more lines (e to edit)", none of its
  text. The TODO is searched for and opened by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Water the plants"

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

  spex "A one-line description box",
    description: "a box with room for one line shows that line, then the count",
    tags: [:details, :resize] do
    scenario "Water the plants at 800×500" do
      given_ "an 800×500 window", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        AppReset.reset!()
        assert AppReset.wait_for_text?(@title)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "Water the plants is searched for and opened", context do
        # Below the fold at 500 px tall: the search brings it to the top.
        Keyboard.type("/")
        Process.sleep(200)
        Keyboard.type("water")
        assert AppReset.wait_for_todos(&(&1.search == "water"))
        Process.sleep(400)
        AppReset.click_todo!(@title)
        uuid = AppReset.todo!(@title).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        Process.sleep(500)
        {:ok, context}
      end

      then_ "its box starts with the description's first words, then the count", context do
        assert AppReset.wait_for_text?("the fern by the"),
               "the one-line description box shows none of the text"

        assert AppReset.wait_for_text?("… +1 more line"),
               "the one-line box does not count the rest"

        {:ok, context}
      end
    end
  end
end
