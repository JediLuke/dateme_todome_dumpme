defmodule TodoMe.UnseenParentPickNoteSpex do
  @moduledoc """
  In a window too narrow for the column beside the New TODO dialog, a query
  in "Make subtask of…" still says which TODO Enter would pick: a line
  above the field names it, and how many more match.

  From QA B-211 (shift 20261015-120001): at 800×500 the candidates have no
  room and were drawn nowhere, yet Enter made the draft a subtask of the
  first of them, a TODO the user never saw. Typed with real key presses;
  the dialog and the field are pressed by mouse.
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

  spex "Make subtask of… names its pick when the column has no room",
    description: "at 800×500 the line above the field names the TODO Enter picks",
    tags: [:create, :subtasks, :resize] do
    scenario "a query typed into Make subtask of… at 800×500" do
      given_ "the New TODO dialog in an 800×500 window, a title typed", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Water the plants")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type("Tiny window")
        {:ok, context}
      end

      when_ "Make subtask of… is pressed and given a query", context do
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the line above the field names the TODO Enter would pick", context do
        assert AppReset.wait_for_text_matching?(~r/^Enter picks: Water the plants$/),
               "no line names the pick; drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/water/i)))

        {:ok, context}
      end

      when_ "Enter is pressed", context do
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the heading names that TODO as the parent, and the line goes", context do
        assert AppReset.wait_for_text_matching?(~r/^\x{21b3} Water the plants$/u),
               "the heading does not name the picked parent"

        assert AppReset.wait_for_no_text?("Enter picks:"), "the line outlived the pick"
        {:ok, context}
      end
    end
  end
end
