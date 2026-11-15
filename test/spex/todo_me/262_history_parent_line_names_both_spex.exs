defmodule TodoMe.HistoryParentLineNamesBothSpex do
  @moduledoc """
  A History line for a move between parents names the new parent, in a
  pane too narrow for the whole line (QA B-378).

  The line reads `Parent: "Old" (uuid) → "New" (uuid)`. B-364 measured it
  without its *trailing* uuid, but the old parent's uuid sat in the middle,
  so once the names were shortened the edge still cut everything after
  it: at 1000 px the line ended in the old parent's uuid and never said
  where the TODO went. Both moves are made with real key presses in the
  pane's "↳ make subtask of…" field.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @moved "Old idea"
  @first "Plan the cobalt expedition"
  @second "Water the plants"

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

  defp parent_uuid(title) do
    Enum.find_value(AppReset.todo!(title).links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp move_under!(query, parent) do
    AppReset.click_element_at!(:parent_pick_field)
    Process.sleep(300)
    Keyboard.type(query)

    assert AppReset.wait_for_text?("Make subtask of — click"),
           "typing #{inspect(query)} into make subtask of… listed no TODOs"

    Keyboard.chord(:key_enter)
    uuid = AppReset.todo!(parent).uuid

    assert AppReset.wait_for_todos(fn _todos -> parent_uuid(@moved) == uuid end),
           "#{inspect(@moved)} was not moved under #{inspect(parent)}"

    assert AppReset.wait_for_no_text?("Make subtask of — click")
    Process.sleep(300)
  end

  spex "A move between parents in History",
    description: "the line names the new parent when the pane is too narrow for it all",
    tags: [:details, :history, :subtasks, :resize] do
    scenario "a 1000×800 window, Old idea moved under cobalt, then under Water" do
      given_ "Old idea is open in the pane and moved under cobalt", context do
        ViewportResizer.resize(1000, 800)
        Process.sleep(800)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@first)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@moved)} did not open it in the pane"

        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        move_under!("cobalt exp", @first)
        {:ok, context}
      end

      when_ "it is moved under Water the plants the same way", context do
        move_under!("water the", @second)
        {:ok, context}
      end

      then_ "its History line names both parents, the new one included", context do
        assert AppReset.wait_for_text_matching?(~r/Parent: "Plan the.*" → "Water the/),
               "the History line hides the new parent; drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Parent:")))

        {:ok, context}
      end
    end
  end
end
