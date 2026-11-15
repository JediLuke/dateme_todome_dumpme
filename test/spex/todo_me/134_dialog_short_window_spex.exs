defmodule TodoMe.DialogShortWindowSpex do
  @moduledoc """
  The New TODO dialog in an 800×500 window keeps its heading and its
  buttons on screen: the "↳ parent ×" a pick puts beside the heading can be
  pressed, and Create is whole.

  From QA B-025 (shift 20261013-105001; the subtask heading's × found shift
  20261015-170001): the panel was a fixed 556 px, centred, so in a 500 px
  window it hung 28 px off the top and the bottom. The heading was cut in
  half, the × after "↳ parent" sat on the window's top edge, and Create's
  lower edge was past the bottom. Typed with real key presses; the dialog,
  the fields, the × and Create are pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @width 800
  @height 500
  @parent "Water the plants"
  @title "Spex 134 short window"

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

  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id), inspect(id)]
      end) || raise "#{inspect(id)} is not registered"

    b = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    %{left: get.(:left), top: get.(:top), width: get.(:width), height: get.(:height)}
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  spex "The New TODO dialog in a short window",
    description: "the heading's × and Create are on screen at 800×500",
    tags: [:dialog, :resize, :subtasks] do
    scenario "a parent picked at 800×500, then dropped with the heading's ×" do
      given_ "an 800×500 window and the New TODO dialog, opened by mouse", context do
        ViewportResizer.resize(@width, @height)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        # Not Create or the field beside it: before B-025 both ran past the
        # bottom edge, and the then_ below is where that should fail.
        assert AppReset.wait_for_on_screen?([:title_field])
        Process.sleep(300)
        {:ok, context}
      end

      when_ "make subtask of… is pressed, \"water\" typed and Enter pressed", context do
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("water")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        assert AppReset.wait_for_text_matching?(~r/^New subtask$/)
        assert AppReset.wait_for_on_screen?([:dialog_parent_clear])
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the heading's × and Create lie inside the window", context do
        clear = bounds(:dialog_parent_clear)
        create = bounds(:create_todo)

        assert clear.top >= 0,
               "the × after \"↳ #{@parent}\" starts at y=#{clear.top}, above the window"

        assert create.top + create.height <= @height,
               "Create ends at y=#{create.top + create.height}, below the #{@height} px window"

        {:ok, context}
      end

      when_ "the × is pressed, a title typed and Create pressed", context do
        AppReset.click_element_at!(:dialog_parent_clear)
        Process.sleep(500)
        AppReset.click_element_at!(:title_field)
        Process.sleep(300)
        Keyboard.type(@title)
        Process.sleep(300)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the TODO is created top-level", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "Create at 800×500 made no #{inspect(@title)}"

        created = AppReset.todo!(@title)
        assert parent_uuid(created) == nil, "the × did not drop the parent"
        {:ok, context}
      end
    end
  end
end
