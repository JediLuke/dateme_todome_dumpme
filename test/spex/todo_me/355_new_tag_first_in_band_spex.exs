defmodule TodoMe.NewTagFirstInBandSpex do
  @moduledoc """
  "+ new tag …" is the Tags band's first bubble, so it is in sight however
  many labels match (QA F-036, T-131 part A item 1; `design/new-todo/spec.md`
  §8 ticket 5 part A).

  It used to come last. Once the typed text matched more labels than the
  band's rows hold, the bubble that says a typed word will be kept was below
  the fold: drawn only after the band was scrolled, and nothing said it
  scrolled. Here one TODO carries 36 labels sharing "garden", and "garde"
  (no label) is typed into New TODO's Tags at 960×640 and 1680×1005. With no
  wheel the bubble is drawn, before garden01, and a press on it keeps the
  word. Only the new TODO is written; the reset puts the fixture back.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @carrier "Old idea"
  @typed "garde"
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

  defp type_into_tags!({width, height}, title) do
    AppReset.reset!()
    MemexSeeder.write_as_another_client!(@carrier, "spex 355", @labels)
    ViewportResizer.resize(width, height)
    Process.sleep(800)

    AppReset.press_element!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
    Process.sleep(400)
    AppReset.focus_field!(:title_field)
    Keyboard.type(title)
    Process.sleep(300)
    AppReset.focus_field!(:tag_field)
    Process.sleep(300)
    Keyboard.type(@typed)
    assert AppReset.wait_for_text?("garden01"), "the band offers no garden label"
  end

  defp assert_row_first_and_press_it!(title) do
    # No wheel: the bubble is drawn at the band's first scroll.
    assert AppReset.wait_for_text?("+ new tag #{@typed}"),
           "\"+ new tag #{@typed}\" is not drawn until the band is scrolled"

    {new_left, new_top, _w, _h} = AppReset.element_rect!(:tag_new)
    {first_left, first_top, _w, _h} = AppReset.element_rect!({:tag_suggestion, "garden01"})

    assert new_top < first_top or (new_top == first_top and new_left < first_left),
           "the new-tag bubble at (#{new_left}, #{new_top}) comes after garden01 " <>
             "at (#{first_left}, #{first_top})"

    AppReset.press_element!(:tag_new)
    Process.sleep(700)
    {_left, _top, _w, _h} = AppReset.element_rect!({:tag_remove, @typed})
    AppReset.press_element!(:create_todo)

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title and @typed in &1.tags))
           end),
           "#{inspect(title)} was not stored with #{inspect(@typed)}: " <>
             inspect(Enum.find(AppReset.todos().all, &(&1.title == title)))

    carrier = Enum.find(AppReset.todos().all, &(&1.title == @carrier))
    assert Enum.all?(@labels, &(&1 in carrier.tags)), "the carrier lost a label"
  end

  spex "The new-tag bubble is first in the Tags band",
    description:
      "36 labels match \"garde\"; \"+ new tag garde\" is in sight, first, and pressable",
    tags: [:create, :tags, :qa] do
    scenario "at 960×640" do
      when_ "garde is typed into New TODO's Tags", context do
        type_into_tags!({960, 640}, "Spex 355 at 960")
        {:ok, context}
      end

      then_ "the bubble is drawn first, without the wheel, and a press keeps the word",
            context do
        assert_row_first_and_press_it!("Spex 355 at 960")
        {:ok, context}
      end
    end

    scenario "at 1680×1005" do
      when_ "garde is typed into New TODO's Tags", context do
        type_into_tags!({1680, 1005}, "Spex 355 at 1680")
        {:ok, context}
      end

      then_ "the bubble is drawn first, without the wheel, and a press keeps the word",
            context do
        assert_row_first_and_press_it!("Spex 355 at 1680")
        {:ok, context}
      end
    end
  end
end
