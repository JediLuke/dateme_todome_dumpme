defmodule TodoMe.PaneUnseenParentPickNoteSpex do
  @moduledoc """
  A details pane whose subtasks row a short window has hidden still says
  where Enter in "↳ make subtask of…" would move the open TODO: the line
  that names the hidden subtasks names the TODO Enter would pick instead.

  From QA B-213 (shift 20261015-122001): a query typed into the field, then
  the window shrunk to 800×500, hid the field and its candidates but left
  it the keyboard, and Enter moved the TODO under a TODO nobody could see.
  The pane's twin of B-211 (spex 120). Typed with real key presses; the
  TODO and the field are pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @moved "Write TodoMe spex"
  @parent "Water the plants"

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

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "Make subtask of… names its pick when a short window hides it",
    description: "at 800×500 the pane's hidden-subtasks line names the TODO Enter moves it under",
    tags: [:subtasks, :details, :resize] do
    scenario "a query typed, then the window shrunk" do
      given_ "a TODO open in the pane, with a query in make subtask of…", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the TODO did not open"
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("wat")
        assert AppReset.wait_for_text?("Make subtask of — click"), "the query listed no TODOs"
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "the window is shrunk to 800×500", context do
        ViewportResizer.resize(800, 500)
        {:ok, context}
      end

      then_ "the hidden-subtasks line names the TODO Enter would move it under", context do
        assert AppReset.wait_for_text_matching?(~r/^Enter moves under: Water the plants$/),
               "nothing names the pick; drawn: " <>
                 inspect(
                   Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/hidden|Enter/))
                 )

        {:ok, context}
      end

      when_ "Enter is pressed", context do
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is moved under the named one, and the line goes", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@moved)) == context.parent.uuid
               end),
               "Enter moved nothing: #{inspect(stored(@moved).links)}"

        assert AppReset.wait_for_no_text?("Enter moves under:"), "the line outlived the move"
        {:ok, context}
      end
    end
  end
end
