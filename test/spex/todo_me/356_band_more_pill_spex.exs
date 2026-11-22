defmodule TodoMe.BandMorePillSpex do
  @moduledoc """
  The Tags band's "+N more" / "↑ top" pill (QA F-036, T-131 part A2b;
  `design/new-todo/spec.md` §8 ticket 5 (b), (c), acceptance 9b and 9c).

  With more matching labels than the band's rows hold, nothing said the
  band scrolled, and in the details editor, whose band ignores the wheel,
  the labels past its fold could not be reached by mouse at all. Now the
  band keeps a right-hand gutter whose foot holds a pinned pill: "+N more"
  scrolls the band by whole rows, and at the end it reads "↑ top" and takes
  the band back to its first row.

  One TODO carries 36 labels sharing "garden". New TODO at 960×640: the
  pill sits 6 from the band's right edge with its top level with the last
  row's; presses walk to "↑ top", which goes back to "+ new tag garde" with
  Tags still taking keys; then the end again and a press on garden36 stores
  it. The details editor at 1280×800: "arden", pill presses alone reach
  garden36, and Save stores it. The reset puts the fixture back.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @carrier "Old idea"
  @edited "Fix the leaking tap"
  @labels for n <- 1..36, do: "garden" <> String.pad_leading(to_string(n), 2, "0")

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    size = ViewportResizer.viewport_size()

    on_exit(fn ->
      {width, height} = size
      ViewportResizer.resize(width, height)
      AppReset.reset!()
    end)

    :ok
  end

  defp seed!({width, height}) do
    AppReset.reset!()
    MemexSeeder.write_as_another_client!(@carrier, "spex 356", @labels)
    ViewportResizer.resize(width, height)
    Process.sleep(800)
  end

  # The pill is pinned in the gutter's foot: 6 from the band's right edge,
  # its top level with the band's last whole row of bubbles (26 a row, the
  # bubble 22 high, 4 above the band's bottom).
  defp assert_pill_pinned! do
    assert AppReset.wait_for_on_screen?([:tag_band_more]), "the band draws no \"+N more\" pill"
    {band_left, band_top, band_w, band_h} = AppReset.element_rect!(:tag_band)
    {pill_left, pill_top, pill_w, pill_h} = AppReset.element_rect!(:tag_band_more)

    assert_in_delta pill_left + pill_w,
                    band_left + band_w - 6,
                    1.5,
                    "the pill's right edge is not 6 from the band's"

    assert_in_delta pill_top,
                    band_top + band_h - 4 - 22,
                    1.5,
                    "the pill's top is not level with the last row's (band #{band_h} high)"

    assert_in_delta pill_h, 22, 1.5
  end

  # Presses the pill until it reads "↑ top"; at most `limit` presses.
  defp press_to_end!(limit \\ 12) do
    Enum.reduce_while(1..limit, nil, fn n, _acc ->
      AppReset.press_element!(:tag_band_more)
      Process.sleep(500)

      if AppReset.wait_for_text?("↑ top", 300),
        do: {:halt, n},
        else: {:cont, nil}
    end) || flunk("#{limit} presses on \"+N more\" never reached \"↑ top\"")
  end

  spex "The Tags band's \"+N more\" pill scrolls it",
    description:
      "36 labels match: the pill says more, scrolls by press, and goes back to the top",
    tags: [:create, :tags, :qa] do
    scenario "New TODO at 960×640" do
      when_ "garde is typed into New TODO's Tags", context do
        seed!({960, 640})
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type("Spex 356 pill")
        Process.sleep(300)
        AppReset.focus_field!(:tag_field)
        Process.sleep(300)
        Keyboard.type("garde")
        assert AppReset.wait_for_text?("+ new tag garde"), "the band offers no new tag"
        {:ok, context}
      end

      then_ "a \"+N more\" pill is pinned on the last row's line", context do
        assert AppReset.wait_for_text_matching?(~r/^\+\d+ more$/),
               "the pill does not say how many more"

        assert_pill_pinned!()
        {:ok, context}
      end

      then_ "presses scroll to the end, where it reads \"↑ top\"", context do
        AppReset.press_element!(:tag_band_more)

        assert AppReset.wait_for_no_text?("+ new tag garde"),
               "a press on \"+N more\" did not scroll the band"

        press_to_end!()
        assert AppReset.wait_for_text?("garden36"), "the band's end does not show garden36"
        assert_pill_pinned!()
        {:ok, context}
      end

      then_ "\"↑ top\" goes back to the first row, and Tags still takes keys", context do
        AppReset.press_element!(:tag_band_more)
        assert AppReset.wait_for_text?("+ new tag garde"), "\"↑ top\" did not go back"
        assert AppReset.wait_for_no_text?("↑ top"), "the pill still reads \"↑ top\" at the top"
        Process.sleep(300)
        Keyboard.type("n")

        assert AppReset.wait_for_text?("+ new tag garden"),
               "a letter typed after the pill's press did not reach Tags"

        {:ok, context}
      end

      then_ "garden36, reached by the pill, is stored by a press", context do
        press_to_end!()
        AppReset.press_element!({:tag_suggestion, "garden36"})
        Process.sleep(700)
        {_left, _top, _w, _h} = AppReset.element_rect!({:tag_remove, "garden36"})
        AppReset.press_element!(:create_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Spex 356 pill" and "garden36" in &1.tags))
               end),
               "the new TODO was not stored with garden36: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Spex 356 pill")))

        carrier = Enum.find(AppReset.todos().all, &(&1.title == @carrier))
        assert Enum.all?(@labels, &(&1 in carrier.tags)), "the carrier lost a label"
        {:ok, context}
      end
    end

    scenario "the details editor at 1280×800, where the wheel does nothing" do
      when_ "arden is typed into the editor's Tags", context do
        seed!({1280, 800})
        AppReset.click_todo!(@edited)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end), "Edit did not open"
        Process.sleep(500)
        AppReset.focus_field!(:tag_editor)
        Process.sleep(300)
        Keyboard.type("arden")
        assert AppReset.wait_for_text?("garden01"), "the band offers no garden label"
        {:ok, context}
      end

      then_ "the pill walks the band to garden36, and Save stores it", context do
        assert_pill_pinned!()
        press_to_end!()
        assert_pill_pinned!()
        AppReset.press_element!({:tag_suggestion, "garden36"})
        Process.sleep(700)
        {_left, _top, _w, _h} = AppReset.element_rect!({:tag_remove, "garden36"})
        AppReset.press_element!(:save_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @edited and "garden36" in &1.tags))
               end),
               "#{@edited} was not stored with garden36"

        carrier = Enum.find(AppReset.todos().all, &(&1.title == @carrier))
        assert Enum.all?(@labels, &(&1 in carrier.tags)), "the carrier lost a label"
        {:ok, context}
      end
    end
  end
end
