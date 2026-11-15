defmodule TodoMe.RefusedSaveThenSearchSpex do
  @moduledoc """
  Save pressed by mouse on a blank title is refused, and when no field had
  the keyboard the title takes it 150 ms later (B-116), unless something
  else has taken the keyboard since: the search bar or the description
  pressed inside that window keeps it.

  From QA B-427 (shift 20261018-214001; B-426's leftover lead): the
  `:refocus_title` hand-back checked only its own flag, so a press on the
  search bar (or the description) just after the refused Save lost the
  keyboard to the title, and what was typed next went into the title: a
  description typed that way became the TODO's title on the next Save. On a
  busy machine the window is the pane's lag, not 150 ms. Typed with real
  key presses; Save, the bar and the description are pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @open "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # `@open` in the editor with its title emptied, and the search bar (left
  # empty) holding the keyboard, so the refused Save blurs no editor field.
  defp blank_title_with_bar_focused! do
    AppReset.reset!()
    assert AppReset.wait_for_text?(@open)
    Process.sleep(300)
    AppReset.click_todo!(@open)
    uuid = AppReset.todo!(@open).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
    Process.sleep(600)
    Keyboard.type("e")
    assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
    Process.sleep(400)
    Keyboard.chord(:key_a, [:ctrl])
    Keyboard.chord(:key_backspace)
    Process.sleep(300)
    AppReset.click_element_at!(:search_field)

    assert AppReset.wait_for_view(&(&1.focus == :search)),
           "the bar press left focus at #{inspect(AppReset.view().focus)}"

    Process.sleep(400)
    %{uuid: uuid, save: screen_point!(:save_todo)}
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "A refused Save hands the title nothing once the keys went elsewhere",
    description: "Save refused on a blank title, then the search bar or the description",
    tags: [:edit, :details, :validation, :search, :focus] do
    scenario "Save refused, then the search bar pressed 40 ms later" do
      given_ "\"Old idea\" in the editor, title emptied, the search bar focused", context do
        {:ok, Map.merge(context, blank_title_with_bar_focused!())}
      end

      when_ "Save is pressed, the search bar 40 ms later, and water typed", context do
        {sx, sy} = context.save
        {bx, by} = screen_point!(:search_field)
        Probes.click(sx, sy)
        Process.sleep(40)
        Probes.click(bx, by)
        Process.sleep(600)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the search reads water and the title is still not saved", context do
        assert AppReset.wait_for_todos(&(&1.search == "water")),
               "the search reads #{inspect(AppReset.todos().search)} and focus is " <>
                 "#{inspect(AppReset.view().focus)}: the title took the keyboard back"

        assert AppReset.view().focus == :search
        assert AppReset.view().editing?, "the presses left the editor"
        assert stored(context.uuid).title == @open
        {:ok, context}
      end
    end

    scenario "Save refused, then the description pressed 40 ms later" do
      given_ "\"Old idea\" in the editor, title emptied, the search bar focused", context do
        {:ok, Map.merge(context, blank_title_with_bar_focused!())}
      end

      when_ "Save is pressed, the description 40 ms later, and zzz typed", context do
        {sx, sy} = context.save
        {dx, dy} = screen_point!(:description_editor)
        Probes.click(sx, sy)
        Process.sleep(40)
        Probes.click(dx, dy)
        Process.sleep(600)
        Keyboard.type("zzz")
        Process.sleep(300)
        {:ok, context}
      end

      # Still blank, so this Save is refused too, and B-116's own path hands
      # the title the keys as the description blurs.
      when_ "Save is pressed again, then T typed and Ctrl+S pressed", context do
        Probes.click_element("save_todo")
        Process.sleep(600)

        assert AppReset.view().editing?,
               "Save went through: the title took zzz (stored title " <>
                 "#{inspect(stored(context.uuid).title)})"

        Keyboard.type("T")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the title is T and the description holds zzz", context do
        assert AppReset.wait_for_todos(fn _ -> stored(context.uuid).title == "T" end),
               "stored title #{inspect(stored(context.uuid).title)}"

        assert String.contains?(stored(context.uuid).data || "", "zzz"),
               "stored description #{inspect(stored(context.uuid).data)}"

        {:ok, context}
      end
    end
  end
end
