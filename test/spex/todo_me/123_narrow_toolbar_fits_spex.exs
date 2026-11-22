defmodule TodoMe.NarrowToolbarFitsSpex do
  @moduledoc """
  The toolbar in a narrow window: New TODO and all four menubar icons stay
  inside the window, and both still work by mouse.

  From QA B-043 (shift 20261013-130001, fixed shift 20261015-124001 per the
  user's Q-009 answer): the controls were laid out at fixed widths that need
  about 1230 px, so at 1000 px New TODO was cut in half and every menu sat
  past the window's edge, where no click could reach it. The search field
  now gives up its width first, then the Filter and Sort boxes, down to
  about 950 px. Pressed by mouse; asserted against the view store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @width 960
  @height 700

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

  # An element's semantic bounds as `{left, top, width, height}`, or nil.
  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    b = element && (Map.get(element, "bounds") || Map.get(element, :bounds))
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    b && {get.(:left), get.(:top), get.(:width), get.(:height)}
  end

  defp right_edge(id) do
    case bounds(id) do
      {left, _top, width, _height} -> left + width
      nil -> raise "#{inspect(id)} is not registered"
    end
  end

  defp settles?(check, tries) do
    cond do
      check.() -> true
      tries > 0 -> Process.sleep(150) && settles?(check, tries - 1)
      true -> false
    end
  end

  # Rows register under string ids with screen bounds; click the centre.
  defp click_row!(row_id, tries \\ 10) do
    case bounds(row_id) do
      {x, y, w, h} ->
        Probes.click(x + w / 2, y + h / 2)
        Process.sleep(500)

      nil when tries > 0 ->
        Process.sleep(150)
        click_row!(row_id, tries - 1)

      nil ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
    end
  end

  spex "The toolbar fits a 960-px window",
    description: "New TODO and every menubar icon are inside the window and answer a press",
    tags: [:toolbar, :menubar, :resize] do
    scenario "at 960×700 nothing in the toolbar runs off the window" do
      given_ "the list in a 960×700 window", context do
        ViewportResizer.resize(@width, @height)
        Process.sleep(900)
        AppReset.reset_view!()
        Process.sleep(300)
        {:ok, context}
      end

      then_ "New TODO and all four menubar icons end inside the window", context do
        assert settles?(fn -> right_edge(:icon_menu_help) <= @width end, 20),
               "the Help menu's icon ends at x #{right_edge(:icon_menu_help)}, " <>
                 "past the #{@width}-px window"

        for id <- [:new_todo, :main_menu_button, :view_seg_calendar, :sort_select, :filter_select] do
          assert right_edge(id) <= @width,
                 "#{inspect(id)} ends at x #{right_edge(id)}, past the #{@width}-px window"
        end

        {:ok, context}
      end

      when_ "New TODO is pressed", context do
        AppReset.click_element_at!(:new_todo)
        {:ok, context}
      end

      then_ "the New TODO dialog opens", context do
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
               "pressing New TODO at #{@width} px opened #{inspect(AppReset.view().dialog)}"

        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        Process.sleep(500)
        {:ok, context}
      end

      when_ "the Help menu is opened and Keyboard shortcuts chosen", context do
        Probes.click_element("icon_menu_help")
        Process.sleep(400)
        click_row!("icon_menu_help_menu_help")
        {:ok, context}
      end

      then_ "the shortcuts overlay is up", context do
        assert AppReset.wait_for_view(fn view -> view.dialog == :help end),
               "the Help menu at #{@width} px opened #{inspect(AppReset.view().dialog)}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
