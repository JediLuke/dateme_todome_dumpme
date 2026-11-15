defmodule TodoMe.ToolbarTextThatFitsSpex do
  @moduledoc """
  The toolbar draws text that fits its room whole: the empty search bar's
  hint, and the Sort box's "Priority (low first)", at the default window.

  From QA B-384 (shift 20261018-092001): the search hint's `hint_text/2`
  and `Dropdown`'s `shorten/2` called `FontMetrics.shorten/5` directly,
  which keeps room for its "…" even when the text fits. At 1680 the hint
  (237.6 px in 244) read `…due:<7…`, and the Sort box (192 px in 195)
  read `Priority (low first…`.

  Black-box: the hint is brought back by typing and clearing the bar; the
  sort is picked from the open Sort list with a press.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @hint "search — try tag: status: due:<7d"
  @low_first "Priority (low first)"
  @low_first_index 2

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp runs, do: ScenicMcp.Query.rendered_text_list()

  # The drawn runs that start like `text`: the whole text, or its cut.
  defp drawn_like(text) do
    lead = String.slice(text, 0, 12)
    Enum.filter(runs(), &String.starts_with?(&1, lead))
  end

  defp wait_until(fun) do
    Enum.any?(1..30, fn _try -> fun.() || (Process.sleep(100) && false) end)
  end

  spex "Toolbar text that fits its room is drawn whole",
    description: "the search hint and the Sort box keep their last letters",
    tags: [:search, :sort, :toolbar] do
    scenario "the search hint, after the bar is typed in and cleared" do
      given_ "the default window with text typed in the search bar", context do
        AppReset.reset!()
        assert AppReset.wait_for_on_screen?([:search_field])
        Process.sleep(300)
        AppReset.click_element_at!(:search_field)
        Process.sleep(300)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_view(&(&1.focus == :search)), "the bar never took the keyboard"
        assert wait_until(fn -> drawn_like(@hint) == [] end), "the hint stayed over the text"
        {:ok, context}
      end

      when_ "the text is selected and deleted", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        wait_until(fn -> drawn_like(@hint) != [] end)
        {:ok, context}
      end

      then_ "the hint reads whole, due:<7d and all", context do
        assert drawn_like(@hint) == [@hint],
               "a hint that fits its room was cut: #{inspect(drawn_like(@hint))}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "the Sort box after Priority (low first) is picked" do
      given_ "the default window with the Sort box closed", context do
        AppReset.reset!()
        assert AppReset.wait_for_on_screen?([:sort_select])
        Process.sleep(300)
        {:ok, context}
      end

      when_ "Priority (low first) is pressed in the open Sort list", context do
        AppReset.choose_option!(:sort_select, @low_first_index)

        assert AppReset.wait_for_todos(&(&1.sort == :priority_low)),
               "the Sort list's third row did not choose Priority (low first)"

        # The list is closed once its other rows are no longer drawn.
        assert wait_until(fn -> "Oldest first" not in runs() end), "the Sort list stayed open"
        {:ok, context}
      end

      then_ "the Sort box names it whole", context do
        assert drawn_like(@low_first) == [@low_first],
               "a sort name that fits its box was cut: #{inspect(drawn_like(@low_first))}"

        {:ok, context}
      end
    end
  end
end
