defmodule TodoMe.ResizeKeepsParentPickSpex do
  @moduledoc """
  A window resize keeps what the details pane's "↳ make subtask of…" field
  holds: the typed query stays on screen with the keyboard, and the next
  keys and Enter pick from it.

  From QA B-206 (shift 20261015-111002), B-203's leftover: the field's
  width follows the pane's, so a resize re-inited it empty and unfocused
  while its candidates stayed up for the vanished query. Typed with real
  key presses; the TODO is opened and the field pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"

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

  spex "A resize keeps make subtask of…'s query",
    description: "the field keeps its text and keyboard through a new window size",
    tags: [:subtasks, :details, :resize] do
    scenario "a query typed before a resize takes more typing and Enter after it" do
      given_ "a query typed into make subtask of… at 1680×1005", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_text?("Make subtask of — click")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the window is resized to 1100×720", context do
        ViewportResizer.resize(1100, 720)
        Process.sleep(1_200)
        {:ok, context}
      end

      then_ "the field still shows the query", context do
        assert AppReset.wait_for_text_matching?(~r/^cobalt$/),
               "after the resize make subtask of… no longer shows \"cobalt\""

        {:ok, context}
      end

      then_ "the next keys add to it, and Enter moves the TODO under the match", context do
        Keyboard.type(" exp")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        target = AppReset.todo!(@parent).uuid

        assert AppReset.wait_for_todos(fn _todos -> parent_uuid(stored(@moved)) == target end),
               "\" exp\" + Enter after the resize did not move #{inspect(@moved)} under " <>
                 "#{inspect(@parent)}; view: #{inspect(Map.take(AppReset.view(), [:focus, :editing?, :dialog]))}"

        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end
    end
  end
end
