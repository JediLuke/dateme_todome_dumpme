defmodule TodoMe.EditorBandPressKeepsTypingSpex do
  @moduledoc """
  A press on the empty space of the details editor's label band leaves the
  Tags field with the keyboard and with what was half typed in it: the rest
  of the label, its Enter, and Ctrl+S all land.

  From QA B-374 (shift 20261017-233001; this half shift 20261018-000001):
  the band's rect takes a press so nothing under it does (B-142), but the
  pane let it fall to its catch-all. The press blurred Tags, closed the band
  and dropped the query, and nothing gave the keyboard back. Spex 257 drives
  the dialog's band; this one the editor's, whose bounds are pane-local, so
  the press point comes from `hover_element/1`. Typed with real key presses;
  the band pressed by mouse at its centre, right of its only bubble;
  asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @seeded "q258-garden"
  @label "q258-late"
  @title "Read Widgex guide"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    # One label in the memex starting "q258-", so the band offers one bubble
    # at its left and its centre is empty.
    MemexSeeder.write_as_another_client!("Old idea", "spex 258", [@seeded])
    :ok
  end

  # The band's labels sit in a translated group, so their registered bounds
  # are group-local: ask the driver whether it can find one on screen.
  defp offered?(label, tries \\ 15) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => inspect({:tag_suggestion, label})}) do
      {:ok, _} ->
        true

      _ when tries > 1 ->
        Process.sleep(200)
        offered?(label, tries - 1)

      _ ->
        false
    end
  end

  spex "A press on the editor's label band keeps Tags typing",
    description: "the label finished after pressing the band's empty space is saved whole",
    tags: [:edit, :tags, :focus, :mouse] do
    scenario "half a label typed, the band's empty space pressed, the rest typed" do
      given_ "a TODO in the editor with \"q258-\" in Tags and the band open", context do
        AppReset.reset_view!()
        todo = AppReset.todo!(@title)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> @seeded in t.tags end))
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        Process.sleep(400)
        AppReset.focus_field!(:tag_editor)
        Process.sleep(200)
        Keyboard.type("q258-")
        Process.sleep(400)
        assert offered?(@seeded), "the band does not offer #{inspect(@seeded)}"
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the band's centre is pressed, then \"late\", Enter and Ctrl+S", context do
        {:ok, %{position: %{x: x, y: y}}} =
          ScenicMcp.Tools.hover_element(%{"element_id" => "tag_band"})

        Probes.click(round(x), round(y))
        Process.sleep(600)
        assert AppReset.view().editing?, "the press left the editor"
        Keyboard.type("late")
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the TODO carries the whole label, half typed before the press", context do
        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S did not save: still editing"

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && @label in todo.tags
               end),
               "no #{inspect(@label)}: tags are " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).tags)

        {:ok, context}
      end
    end
  end
end
