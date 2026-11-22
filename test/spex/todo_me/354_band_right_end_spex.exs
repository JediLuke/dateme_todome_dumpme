defmodule TodoMe.BandRightEndSpex do
  @moduledoc """
  + New TODO and the dots sit at the band's right end (T-97 2b-2c; shell
  spec §2, §7 item 8): the dots' right edge as far from the window's right
  edge as search is from its left, + New TODO's right edge 12 left of the
  dots, at 1680, 1280 and 960. Across the resizes the search field keeps
  the keyboard and its text. That holds whether the bar only moved them
  (1680 → 1280, by translate) or drew itself again (to 960, where the band
  squeezes), so this checks the outcome, not which path ran.

  Controls are found by their registered bounds, not by fixed points.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> ViewportResizer.resize(1680, 1005) end)
    :ok
  end

  defp right(id) do
    {left, _top, width, _height} = AppReset.element_rect!(id)
    left + width
  end

  defp left(id), do: elem(AppReset.element_rect!(id), 0)

  # The bar redraws after the root hears the new size: wait for the dots
  # to land where `width` puts them, then check the rest.
  defp assert_right_end(width) do
    # The band's left inset, where search starts (shell spec §7 item 8).
    inset = 12

    landed? =
      Enum.any?(1..30, fn _ ->
        Process.sleep(100)
        abs(width - right(:main_menu_button) - inset) <= 2
      end)

    assert landed?,
           "at #{width} the dots end at #{right(:main_menu_button)}, not #{inset} from the edge"

    gap = left(:main_menu_button) - right(:new_todo)
    assert abs(gap - 12) <= 2, "at #{width} + New TODO ends #{gap} left of the dots, not 12"
  end

  spex "The band's right end",
    description: "+ New TODO and the dots follow the window's right edge",
    tags: [:toolbar, :resize, :menubar] do
    scenario "1680, 1280, 960 and back, with search focused and typed into" do
      given_ "a 1680 window with 'pl' typed in search", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        AppReset.focus_field!(:search_field)
        Keyboard.type("pl")
        assert AppReset.wait_for_todos(&(&1.search == "pl")), "search did not take 'pl'"
        {:ok, context}
      end

      then_ "at 1680 the dots and + New TODO end at the right inset", context do
        assert_right_end(1680)
        {:ok, context}
      end

      when_ "the window goes to 1280", context do
        ViewportResizer.resize(1280, 800)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "they follow the edge, and search still has its keyboard and text", context do
        assert_right_end(1280)
        Keyboard.type("a")

        assert AppReset.wait_for_todos(&(&1.search == "pla")),
               "search lost the keyboard or its text in the resize: " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end

      when_ "the window goes back to 1680", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "they move back, and search still types", context do
        assert_right_end(1680)
        Keyboard.type("n")

        assert AppReset.wait_for_todos(&(&1.search == "plan")),
               "search lost the keyboard or its text going back: " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end

      when_ "the window goes to 960", context do
        ViewportResizer.resize(960, 640)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the right end still sits at the inset", context do
        assert_right_end(960)
        {:ok, context}
      end
    end
  end
end
