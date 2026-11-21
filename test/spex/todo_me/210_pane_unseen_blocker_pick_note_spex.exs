defmodule TodoMe.PaneUnseenBlockerPickNoteSpex do
  @moduledoc """
  A details pane whose "+ blocked by…" field a shrink has parked still says
  what Enter in it would do: the line on the Description label's row names
  the TODO Enter would make the open one wait on.

  From QA B-318 (shift 20261017-040001): a query typed into the field, then
  the window shrunk to 1000×700, hid the field and its candidates but left
  it the keyboard, and Enter made the TODO wait on a TODO nobody could see.
  The blocked-by twin of B-213 (spex 122). Typed with real key presses; the
  TODO and the field are pressed by mouse. Since T-121 a 1000×700 pane
  draws the field on the Subtasks section's first row, and since T-95
  part 2 a 1000×590 one has room for its own row: the shrink goes to
  1000×500, where it is still parked.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @waiting "Fix the leaking tap"
  @blocker "Plan the cobalt expedition"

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

  defp blocker_uuids(title) do
    case Enum.find(AppReset.todos().all, &(&1.title == title)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "Blocked by… names its pick when a shrink parks it",
    description: "at 1000×500 the pane's note line names the TODO Enter makes it wait on",
    tags: [:links, :details, :resize] do
    scenario "a query typed, then the window shrunk" do
      given_ "a TODO open in the pane, with a query in blocked by…", context do
        ViewportResizer.resize(1100, 800)
        Process.sleep(900)
        AppReset.reset!()
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        uuid = AppReset.todo!(@waiting).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the TODO did not open"
        assert AppReset.wait_for_on_screen?([:subtask_field])
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("cobalt")

        assert AppReset.wait_for_on_screen?([:blocker_pick_0]),
               "the query listed no TODOs; focus #{inspect(AppReset.view().focus)}, drawn: " <>
                 inspect(
                   Enum.filter(
                     ScenicMcp.Query.rendered_text_list(),
                     &(&1 =~ ~r/cob|Blocked|blocked/)
                   )
                 )

        {:ok, Map.put(context, :blocker, AppReset.todo!(@blocker))}
      end

      when_ "the window is shrunk to 1000×500", context do
        ViewportResizer.resize(1000, 500)
        {:ok, context}
      end

      then_ "the note line names the TODO Enter would make it wait on", context do
        assert AppReset.wait_for_text_matching?(~r/^Enter adds blocked by: Plan the cob/),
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

      then_ "the TODO waits on the named one, and the line goes", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 blocker_uuids(@waiting) == [context.blocker.uuid]
               end),
               "Enter linked nothing: #{inspect(blocker_uuids(@waiting))}"

        assert AppReset.wait_for_no_text?("Enter adds blocked by:"), "the line outlived the link"
        {:ok, context}
      end
    end
  end
end
