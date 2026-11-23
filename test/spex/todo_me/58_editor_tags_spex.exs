defmodule TodoMe.EditorTagsSpex do
  @moduledoc """
  Editing an existing TODO's labels in the details editor, through the same
  tag field, chips and label band as the New TODO dialog.

  From Q-003's answer (QA B-068): "Give the details editor the dialog's tag
  field and chip row through one shared component." Every gesture is a real
  one — typed labels with Enter, × on a chip, a bubble picked by keyboard
  and by mouse, a half-typed label kept on Save — and every assertion is on
  storage. The TODO's system tags (`#TODO`, its date tag) must survive.
  """
  use SexySpex

  # The nine scenarios below are one `spex`, so ExUnit runs them as one test
  # (about 59.6 s alone). They are not split because they build on each other
  # (the eighth needs the label the first stored) and ExUnit shuffles the tests
  # inside a module. Its time limit is every spex's: scripts/run_spex.sh (T-66).

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Fix the leaking tap"
  @other "Old idea"
  @holder "Shipped it"
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Tags in the details editor",
    description: "add, pick, remove and keep labels on an existing TODO",
    tags: [:edit, :tags] do
    scenario "labels added, removed and picked in the editor reach storage" do
      when_ "the editor is opened and two labels are typed, then saved", context do
        todo = AppReset.todo!(@title)
        open_editor!(todo.title)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("spexlabel")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("second")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("save_todo")
        {:ok, Map.merge(context, %{uuid: todo.uuid, before: todo.tags})}
      end

      then_ "storage has both labels and kept the system tags", context do
        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) |> Enum.sort() == ["second", "spexlabel"]
               end),
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        tags = tags(AppReset.todos(), context.uuid)

        for tag <- context.before,
            do: assert(tag in tags, "lost #{inspect(tag)}: #{inspect(tags)}")

        {:ok, context}
      end

      # QA B-178: each step used to remove a chip and pick it back (or
      # cancel) before one Save, so a × that missed left the very set the
      # step expected. Now every × is saved and checked on its own. Saved,
      # a label on no other TODO leaves the band, so (setup, through the
      # store, not the gesture under test) another TODO carries both.
      when_ "spexlabel's chip is pressed with × and the edit saved", context do
        holder = AppReset.todo!(@holder)

        TodoStore.update_todo(holder.uuid, %{
          tags: chips(AppReset.todos(), holder.uuid) ++ ["second", "spexlabel"]
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.sort(labels(todos, holder.uuid)) == ["second", "spexlabel"]
               end)

        remove_and_save!(context.uuid, "spexlabel")
        {:ok, context}
      end

      then_ "storage lost spexlabel and kept second", context do
        assert AppReset.wait_for_todos(fn todos -> labels(todos, context.uuid) == ["second"] end),
               "the × missed: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end

      when_ "spexlabel is picked back from the band by keyboard, third half-typed, and saved",
            context do
        open_editor!(@title)
        AppReset.focus_field!(:tag_editor)
        Keyboard.chord(:key_down)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("third")
        Process.sleep(200)
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "the picked label is back and the half-typed one was kept", context do
        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) |> Enum.sort() == ["second", "spexlabel", "third"]
               end),
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end

      when_ "second's chip is pressed with × and the edit saved", context do
        remove_and_save!(context.uuid, "second")
        {:ok, context}
      end

      then_ "storage lost second and kept the others", context do
        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) |> Enum.sort() == ["spexlabel", "third"]
               end),
               "the × missed: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end

      when_ "second is picked back from the band by mouse", context do
        open_editor!(@title)

        # The band, under the field: second is the only label on offer, so
        # it is the first bubble. Field corner → bubble centre.
        AppReset.focus_field!(:tag_editor)
        {fx, fy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(400)
        Probes.click(fx + 6 + div(chip_width("second"), 2), fy + 38 + 6 + 11)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the label is a chip again: Save stores it", context do
        Probes.click_element("save_todo")

        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) |> Enum.sort() == ["second", "spexlabel", "third"]
               end),
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end

      # A miss of the × alone would still leave storage untouched, so the
      # edit also gains a typed chip: Cancel has to throw both away.
      when_ "a chip is removed, a label typed, and the edit cancelled", context do
        open_editor!(@title)
        current = labels(AppReset.todos(), context.uuid)
        {fx, fy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(300)
        Probes.click(chip_x(fx, chips(AppReset.todos(), context.uuid), hd(current)), chip_y(fy))
        Process.sleep(400)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("notkept")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("cancel_edit")
        {:ok, Map.put(context, :expected, Enum.sort(current))}
      end

      then_ "storage is untouched", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        Process.sleep(500)
        assert labels(AppReset.todos(), context.uuid) |> Enum.sort() == context.expected
        {:ok, context}
      end
    end

    # QA B-138: Enter on a label already chosen did nothing at all, so the
    # text stayed in the field and the next label typed merged into it
    # ("Work" then "work" made a "Workwork" chip; case variants are their
    # own labels, Q-004).
    scenario "a label Entered twice clears the field, so the next one is its own" do
      when_ "dup is Entered twice, then Dup, and the edit saved", context do
        todo = AppReset.todo!(@title)
        before = labels(AppReset.todos(), todo.uuid)
        open_editor!(todo.title)
        AppReset.focus_field!(:tag_editor)

        for label <- ["dup", "dup", "Dup"] do
          Keyboard.type(label)
          Keyboard.chord(:key_enter)
          Process.sleep(300)
        end

        Probes.click_element("save_todo")
        {:ok, Map.merge(context, %{uuid: todo.uuid, before: before})}
      end

      then_ "storage has dup once and Dup, and nothing merged", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) -- context.before != []
               end),
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        added = labels(AppReset.todos(), context.uuid) -- context.before
        assert Enum.sort(added) == ["Dup", "dup"], "added: #{inspect(added)}"
        {:ok, context}
      end
    end

    # QA B-139: Esc with labels showing under the Tags field cancelled the
    # whole edit, title draft and all; U-003 says Esc closes only the open
    # list. The next Esc still cancels.
    scenario "Esc with labels showing closes only them; the draft survives" do
      when_ "another TODO's title is changed, a letter typed in Tags, and Esc pressed",
            context do
        # The labels given above are on the tap, so they show in this band.
        todo = AppReset.todo!(@other)
        open_editor!(todo.title)
        Keyboard.type(" kept")
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("s")
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        Process.sleep(700)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the editor is still open, and Ctrl+S stores the title", context do
        assert AppReset.view().editing?, "the first Esc cancelled the edit"
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title == @other <> " kept"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}"

        {:ok, context}
      end
    end

    # QA B-140: after that Esc, typing on never brought the labels back, so
    # Down found nothing and Enter stored the half-typed "spe" as a new
    # label. The dialog's band comes back with the next keystroke.
    scenario "typing after the band's Esc brings the labels back" do
      when_ "a third TODO's Tags gets s, Esc, then pe, Down, Enter, and Ctrl+S", context do
        todo = AppReset.todo!("Water the plants")
        open_editor!(todo.title)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("s")
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        Process.sleep(500)
        Keyboard.type("pe")
        Process.sleep(400)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has the picked spexlabel, not spe", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos -> labels(todos, context.uuid) != [] end),
               "no label stored"

        assert labels(AppReset.todos(), context.uuid) == ["spexlabel"],
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end
    end

    # QA B-143: a label picked from the band by mouse became a chip, but the
    # press had blurred the Tags field, so nothing had the keyboard: the
    # next label typed went nowhere and Ctrl+S did nothing.
    scenario "after a pick by mouse the Tags field still types" do
      when_ "a fourth TODO's band gets a press on second, then fourth, Enter and Ctrl+S",
            context do
        todo = AppReset.todo!("Write TodoMe spex")
        open_editor!(todo.title)
        # The press lands on the field's origin; less its pane-local bounds,
        # that is where the pane sits in the window.
        {cx, cy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(500)
        field = bounds!(:tag_editor)
        bubble = bounds!({:tag_suggestion, "second"})

        Probes.click(
          round(cx - field.left + bubble.left + bubble.width / 2),
          round(cy - field.top + bubble.top + bubble.height / 2)
        )

        Process.sleep(600)
        Keyboard.type("fourth")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has the picked label and the typed one", context do
        assert AppReset.wait_for_todos(fn todos ->
                 labels(todos, context.uuid) |> Enum.sort() == ["fourth", "second"]
               end),
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}, " <>
                 "editing?: #{AppReset.view().editing?}"

        {:ok, context}
      end
    end

    # QA B-145: after the band's Esc, Down walked a band with no labels in
    # it, so Enter stored the half-typed "spe". Down opens a hidden list.
    scenario "Down after the band's Esc brings the labels back" do
      when_ "a fifth TODO's Tags gets spe, Esc, Down, Enter, and Ctrl+S", context do
        todo = AppReset.todo!("Pay the electricity bill")
        open_editor!(todo.title)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("spe")
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        Process.sleep(500)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has the picked spexlabel, not spe", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos -> labels(todos, context.uuid) != [] end),
               "no label stored"

        assert labels(AppReset.todos(), context.uuid) == ["spexlabel"],
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end
    end

    # QA B-145: a click in the still-focused field after that Esc did not
    # bring the labels back either. The bubble is pressed where it was
    # drawn before the Esc: with the band still hidden that press lands on
    # empty editor space and Save keeps the typed "spe" instead.
    scenario "a click in the Tags field after the band's Esc brings the labels back" do
      when_ "a sixth TODO's Tags gets spe, Esc, a click in the field, a press on spexlabel",
            context do
        todo = AppReset.todo!("Plan the cobalt expedition")
        open_editor!(todo.title)
        {cx, cy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(400)
        Keyboard.type("spe")
        Process.sleep(500)
        field = bounds!(:tag_editor)
        bubble = bounds!({:tag_suggestion, "spexlabel"})
        Keyboard.chord(:key_esc)
        Process.sleep(500)
        Probes.click(cx + 40, cy + 12)
        Process.sleep(500)

        Probes.click(
          round(cx - field.left + bubble.left + bubble.width / 2),
          round(cy - field.top + bubble.top + bubble.height / 2)
        )

        Process.sleep(600)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has the picked spexlabel, not spe", context do
        assert AppReset.wait_for_todos(fn todos -> labels(todos, context.uuid) != [] end),
               "no label stored; editing?: #{AppReset.view().editing?}"

        assert labels(AppReset.todos(), context.uuid) == ["spexlabel"],
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end
    end

    # QA B-146: clicking back into a Tags field that still held "spe" showed
    # the whole vocabulary, so Down + Enter picked its first label ("Dup"),
    # nothing like what the field said.
    scenario "back in a Tags field holding spe, the labels offered match it" do
      when_ "a seventh TODO's Tags gets spe, a click in the description, one back in Tags, Down, Enter",
            context do
        todo = AppReset.todo!("Read Widgex guide")
        open_editor!(todo.title)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("spe")
        Process.sleep(400)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(500)
        AppReset.click_element_at!(:tag_editor)
        Process.sleep(500)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has spexlabel, not the vocabulary's first label", context do
        assert AppReset.wait_for_todos(fn todos -> labels(todos, context.uuid) != [] end),
               "no label stored; editing?: #{AppReset.view().editing?}"

        assert labels(AppReset.todos(), context.uuid) == ["spexlabel"],
               "labels: #{inspect(labels(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end
    end

    # QA Q-028, answered option 2: every ISO day is an ordinary chip in the
    # editor, the Due day's own included; × removes the tag and Due stays.
    scenario "the Due day's tag is a chip: × removes the tag and leaves Due set" do
      when_ "the editor is opened on a TODO with a Due date and its day chip is pressed",
            context do
        AppReset.reset!()
        todo = AppReset.todo!(@title)
        due = due_date_of(AppReset.todos(), todo.uuid)
        day = Date.to_iso8601(due)
        assert day in todo.tags, "the fixture lost its Due day's tag: #{inspect(todo.tags)}"

        open_editor!(todo.title)
        {fx, fy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(300)
        Probes.click(chip_x(fx, chips(AppReset.todos(), todo.uuid), day), chip_y(fy))
        Process.sleep(400)
        Probes.click_element("save_todo")
        {:ok, Map.merge(context, %{uuid: todo.uuid, day: day, due: due})}
      end

      then_ "storage lost the day's tag, kept Due and the marker", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos ->
                 context.day not in tags(todos, context.uuid)
               end),
               "the day chip's × left #{context.day} stored: " <>
                 inspect(tags(AppReset.todos(), context.uuid))

        assert due_date_of(AppReset.todos(), context.uuid) == context.due,
               "removing the day's tag touched Due"

        assert Enum.any?(tags(AppReset.todos(), context.uuid), &(&1 in @markers))
        {:ok, context}
      end
    end
  end

  # Pane-local bounds of a registered element.
  defp bounds!(wanted) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if id == wanted or id == inspect(wanted) or
           (is_atom(wanted) and id == Atom.to_string(wanted)) do
        b = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(b, "left") || Map.get(b, :left),
          top: Map.get(b, "top") || Map.get(b, :top),
          width: Map.get(b, "width") || Map.get(b, :width),
          height: Map.get(b, "height") || Map.get(b, :height)
        }
      end
    end) || raise "#{inspect(wanted)} is not registered"
  end

  # Opens the tap's editor, presses `label`'s chip ×, and saves.
  defp remove_and_save!(uuid, label) do
    open_editor!(@title)
    {fx, fy} = AppReset.click_element_at!(:tag_editor)
    Process.sleep(300)
    Probes.click(chip_x(fx, chips(AppReset.todos(), uuid), label), chip_y(fy))
    Process.sleep(400)
    Probes.click_element("save_todo")
    assert AppReset.wait_for_view(fn view -> not view.editing? end)
  end

  defp open_editor!(title) do
    AppReset.click_todo!(title)
    Process.sleep(600)
    Keyboard.type("e")
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(500)
  end

  defp tags(todos, uuid), do: Enum.find(todos.all, &(&1.uuid == uuid)).tags

  # The user's labels, in storage order: not the TODO marker, not an ISO day.
  defp labels(todos, uuid) do
    todos
    |> tags(uuid)
    |> Enum.reject(&(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))
  end

  # What the editor draws as chips, in storage order: every tag but the
  # marker, ISO days included (Q-028), so a day chip shifts the labels right.
  defp chips(todos, uuid), do: todos |> tags(uuid) |> Enum.reject(&(&1 in @markers))

  # Memelex keeps `meta` as a list of maps; the date may be a Date or ISO.
  defp due_date_of(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{meta: [meta | _rest]} when is_map(meta) ->
        case Map.get(meta, "due_date") do
          %Date{} = date -> date
          iso when is_binary(iso) -> with {:ok, date} <- Date.from_iso8601(iso), do: date
          _missing -> nil
        end

      _no_meta ->
        nil
    end
  end

  # `click_element_at!(:tag_editor)` presses the component's origin, the
  # field's top-left corner, not its centre: the component registers with
  # zero-size bounds (QA B-178; read as a centre, every chip and band press
  # here landed 85px left and 16px high, in the field or on the list). A
  # chip's centre from that corner: chips start 178px right of the field's
  # left edge (the field is 170 wide), sit 6px apart, on the field's middle.
  defp chip_x(field_left, chips, chip) do
    index = Enum.find_index(chips, &(&1 == chip))
    left = chips |> Enum.take(index) |> Enum.map(&(chip_width(&1) + 6)) |> Enum.sum()
    field_left + 178 + left + div(chip_width(chip), 2)
  end

  defp chip_y(field_top), do: field_top + 16

  defp chip_width(label), do: min(String.length(label) * 8 + 22, 150)
end
