defmodule TodoMe.NewTagByMouseSpex do
  @moduledoc """
  A new tag is offered by name, by mouse, in the New TODO dialog (T-101
  part A, Luke's U-134: "being able to add new tags to a TODO when we create
  it").

  The dialog always kept a typed tag (Enter, or Create with it still typed:
  QA B-018), but nothing said so: the empty Tags field was blank, and typing
  a label no TODO carried drew nothing under it. Now the empty field reads
  "+ tag", and the band under it ends with "+ new tag <typed>", which a
  press adds as a chip. Done by presses alone at 1680×1005 and 960×640; only
  the new TODO is written.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @new_tag "woodwork"
  @typed_tag "shed"
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    size = ViewportResizer.viewport_size()
    AppReset.reset!()

    on_exit(fn ->
      {width, height} = size
      ViewportResizer.resize(width, height)
    end)

    :ok
  end

  # Every TODO but `title`, as storage holds it: what the scenario must not touch.
  defp others(todos, title) do
    todos.all
    |> Enum.reject(&(&1.title == title))
    |> Enum.map(&{&1.uuid, &1.title, &1.tags, &1.data, &1.status})
    |> Enum.sort()
  end

  defp labels(todos, title) do
    case Enum.find(todos.all, &(&1.title == title)) do
      %{tags: tags} ->
        Enum.reject(tags, &(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))

      nil ->
        nil
    end
  end

  defp open_new_todo!({width, height}, title) do
    AppReset.reset!()
    ViewportResizer.resize(width, height)
    Process.sleep(800)

    refute Enum.any?(AppReset.todos().all, &(@new_tag in &1.tags)),
           "the fixture already carries #{@new_tag}"

    before = others(AppReset.todos(), title)
    AppReset.press_element!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
    assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
    Process.sleep(400)
    AppReset.focus_field!(:title_field)
    Keyboard.type(title)
    Process.sleep(300)
    AppReset.focus_field!(:tag_field)
    Process.sleep(300)
    before
  end

  defp assert_placeholder! do
    assert AppReset.wait_for_text?("+ tag"), "the empty Tags field draws no \"+ tag\""
  end

  defp type_new_tag! do
    Keyboard.type(@new_tag)
    Process.sleep(500)

    assert AppReset.wait_for_text?("+ new tag #{@new_tag}"),
           "typing a label no TODO carries drew no \"+ new tag\" row"

    # Spelled as the chip it makes: no "#" (QA F-034, T-129).
    assert AppReset.wait_for_no_text?("+ new tag ##{@new_tag}"),
           "the row spells the label with a \"#\" its chip doesn't draw"
  end

  defp press_row_type_and_create! do
    AppReset.press_element!(:tag_new)
    Process.sleep(700)

    # The chip is a shape with an id: it raises if no chip is drawn.
    {_left, _top, _w, _h} = AppReset.element_rect!({:tag_remove, @new_tag})

    assert AppReset.view().dialog == :new_todo, "the press closed the dialog"
    Keyboard.type(@typed_tag)
    Process.sleep(400)
    AppReset.press_element!(:create_todo)
  end

  defp assert_both_tags_only_new_written!(title, before) do
    # Both, in whatever order storage keeps them.
    want = Enum.sort([@new_tag, @typed_tag])

    assert AppReset.wait_for_todos(&((labels(&1, title) || []) |> Enum.sort() == want)),
           "labels now: #{inspect(labels(AppReset.todos(), title))}, want #{inspect(want)}"

    assert others(AppReset.todos(), title) == before, "a TODO other than the new one changed"
  end

  spex "A new tag is offered by name, by mouse",
    description: "\"+ tag\" in the empty field; \"+ new tag …\" in the band, a press adds it",
    tags: [:tags, :create, :new_todo] do
    scenario "at 1680×1005" do
      given_ "a 1680×1005 window, New TODO opened by its button, a title, Tags pressed",
             context do
        {:ok, Map.put(context, :before, open_new_todo!({1680, 1005}, "Fix the shed door"))}
      end

      then_ "the empty Tags field says \"+ tag\"", context do
        assert_placeholder!()
        {:ok, context}
      end

      when_ "a label no TODO carries is typed", context do
        type_new_tag!()
        {:ok, context}
      end

      when_ "its \"+ new tag …\" row is pressed, another typed, and Create pressed", context do
        press_row_type_and_create!()
        {:ok, context}
      end

      then_ "the new TODO carries both tags, and no other TODO changed", context do
        assert_both_tags_only_new_written!("Fix the shed door", context.before)
        {:ok, context}
      end
    end

    scenario "at 960×640" do
      given_ "a 960×640 window, New TODO opened by its button, a title, Tags pressed", context do
        {:ok, Map.put(context, :before, open_new_todo!({960, 640}, "Oil the shed hinge"))}
      end

      then_ "the empty Tags field says \"+ tag\"", context do
        assert_placeholder!()
        {:ok, context}
      end

      when_ "a label no TODO carries is typed", context do
        type_new_tag!()
        {:ok, context}
      end

      when_ "its \"+ new tag …\" row is pressed, another typed, and Create pressed", context do
        press_row_type_and_create!()
        {:ok, context}
      end

      then_ "the new TODO carries both tags, and no other TODO changed", context do
        assert_both_tags_only_new_written!("Oil the shed hinge", context.before)
        {:ok, context}
      end
    end
  end
end
