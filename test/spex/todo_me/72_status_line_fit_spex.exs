defmodule TodoMe.StatusLineFitSpex do
  @moduledoc """
  The status line's message never runs back over the TODO count: one too
  long for the room left is shortened with "…", and one that fits is drawn
  whole.

  From QA B-104 (shift 20261014-043001): creating a TODO with a long title
  in an 800×500 window drew `Created "…"` right-aligned from the window's
  right edge, so it ran off the left edge and overprinted "10 of 10 TODOs".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "A remarkably long title that keeps going well past what any status line could hold in a narrow window"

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

  spex "Status line fit",
    description: "a long message is shortened, never drawn over the count",
    tags: [:layout, :create] do
    scenario "a long title created in an 800×500 window" do
      when_ "a TODO with a long title is created by keyboard", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(800, 500)
        Process.sleep(800)

        create_by_keyboard!()
        {:ok, context}
      end

      then_ "the count is drawn, and the message is shortened with …", context do
        message = "Created \"#{@title}\""
        count = "#{length(AppReset.todos().visible)} of #{length(AppReset.todos().all)} TODOs"
        assert AppReset.wait_for_text?(count), "no #{inspect(count)} on the status line"

        drawn =
          Enum.find(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, "Created"))

        assert drawn, "no Created message on the status line"

        refute drawn == message,
               "the whole #{String.length(message)}-character message is drawn in 800px"

        # The title inside the quotes is what shortens (QA B-298).
        assert String.ends_with?(drawn, "…\""), "shortened without a …: #{inspect(drawn)}"
        assert String.starts_with?(message, String.trim_trailing(drawn, "…\""))
        {:ok, context}
      end
    end

    # The message lives 4 s, so the wide case is its own create, not a resize.
    scenario "the same title created in a 1680×1005 window" do
      when_ "the TODO is created by keyboard at full width", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(800)
        create_by_keyboard!()
        {:ok, context}
      end

      then_ "the message fits and is drawn whole", context do
        message = "Created \"#{@title}\""

        assert AppReset.wait_for_text?(message),
               "at 1680px the message is not drawn whole: " <>
                 inspect(
                   Enum.find(
                     ScenicMcp.Query.rendered_text_list(),
                     &String.starts_with?(&1, "Created")
                   )
                 )

        {:ok, context}
      end
    end
  end

  defp create_by_keyboard! do
    Keyboard.type("n")
    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
    Process.sleep(600)
    Keyboard.type(@title)
    Keyboard.chord(:key_enter)

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == @title)) end),
           "Enter did not create the TODO"
  end
end
