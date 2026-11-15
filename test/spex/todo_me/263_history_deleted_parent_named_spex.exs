defmodule TodoMe.HistoryDeletedParentNamedSpex do
  @moduledoc """
  A History line for a move away from a deleted parent names that parent
  by its title, so the line still reaches the new one in a narrow pane
  (QA B-379, B-378's cousin). Lines written before the fix name it by
  its bare uuid, and stay in the memex: in a narrow pane that uuid is
  shortened, so the new parent is still named.

  A parent deleted by another memex client leaves its subtask's
  `subtask_of` link behind. Moving that subtask under another TODO wrote
  `Parent: <bare uuid> → "New" (uuid)`: the old parent unnamed, and at
  1000 px the edge cut the line inside that uuid, so it never said where
  the TODO went. The move is made with real key presses in the pane's
  "↳ make subtask of…" field.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @moved "Old idea"
  @first "Plan the cobalt expedition"
  @second "Water the plants"
  @old_line ~s(Parent: deadbeef-0000-4000-8000-000000000379 → "Water the plants" ) <>
              ~s[(11112222-e72a-408b-a8c1-1234567890ab)]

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

  spex "A move away from a deleted parent in History",
    description: "the line names the deleted parent and the new one in a narrow pane",
    tags: [:details, :history, :subtasks, :resize] do
    scenario "a 1000×800 window, Old idea under cobalt, cobalt deleted elsewhere, then under Water" do
      given_ "Old idea is moved under cobalt, and another client deletes cobalt", context do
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
        gone = AppReset.todo!(@first).uuid
        MemexSeeder.delete_prefixed_as_another_client!(@first)
        assert parent_uuid(@moved) == gone, "the deleted parent's link was not left behind"
        Process.sleep(500)
        {:ok, context}
      end

      when_ "Old idea is moved under Water the plants in the pane", context do
        move_under!("water the", @second)
        {:ok, context}
      end

      then_ "its History line names the deleted parent and the new one", context do
        assert AppReset.wait_for_text_matching?(~r/Parent: "Plan the.*" → "Water the/),
               "the History line hides a parent; drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Parent:")))

        {:ok, context}
      end
    end

    scenario "a 1000×800 window, Old idea with a History line written before the fix" do
      given_ "Old idea's History has a move line naming its old parent by bare uuid", context do
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.append_history_as_another_client!(@moved, @old_line)
        assert AppReset.wait_for_text?(@first)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "Old idea is opened in the pane", context do
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@moved)} did not open it in the pane"

        {:ok, context}
      end

      then_ "the old line shortens that uuid and names the new parent", context do
        assert AppReset.wait_for_text_matching?(~r/Parent: deadbeef… → "Water the/),
               "the History line hides the new parent; drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Parent:")))

        {:ok, context}
      end
    end
  end
end
