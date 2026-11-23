defmodule TodoMe.TagsSpex do
  @moduledoc """
  Labels on the New TODO dialog, TiddlyWiki style.

  From the 2026-08-30 request: "clicking in shows all the possible tags,
  typing narrows, and we can even add new tags — even stuff like due date
  etc, all that would be useful to have on this 'new todo' interface."

  The written-down version of the hand-QA that built it, which caught one
  real bug worth remembering: the due-date calendar hangs *below* the
  dialog's panel, and the panel-bounds guard on the scrim read a click on
  the calendar's lower weeks as click-outside and dismissed the whole
  dialog. The guard now carves out the picker's drop zone.

  Creation is asserted the loose-coupling way: one record must come out
  carrying the user's tags AND the ISO date tag AND the meta date — every
  spelling a consumer in the constellation might read.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  # The dialog's rows, relative to its panel: the tags field, the label band
  # under it, and the priority/status/due controls under that.
  @tags_y 288
  @band_y 326
  @controls_y 444

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Tags on the dialog",
    description: "type-to-add, suggestions that narrow, chips, and a due date",
    tags: [:journey, :tags] do
    scenario "a TODO created with tags and a due date carries every spelling" do
      when_ "tags are typed, a date picked, and the TODO created", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()

        Keyboard.type("Tagged fixture")
        Process.sleep(300)

        # Into the tags field; type one tag, enter; then a second.
        focus_tag_field!(bx, by)
        Keyboard.type("home")
        Process.sleep(250)
        Probes.send_keys("enter", [])
        Process.sleep(350)
        Keyboard.type("urgent")
        Process.sleep(250)
        Probes.send_keys("enter", [])
        Process.sleep(350)

        # Chips cannot be asserted through the text extraction: scenic_mcp's
        # `rendered_text` parses only list-form scripts and silently drops a
        # scene's re-pushed (compiled) script, so everything a scene draws
        # after its first push is invisible to it — chips, suggestions, the
        # picker's chosen date. (Upstream note filed.) Pixels are honest:
        # the chip's rounded rect is `surface_raised` at the chips row.
        assert eventually(fn ->
                 {:ok, shot} = screenshot("/tmp/spex27_chips.png")
                 chip_pixels?(shot, bx + 24 + 178 + 10, by + @tags_y + 16)
               end),
               "typed a tag and pressed enter, and no chip appeared"

        # Due date: open the picker and click the 10th of this month.
        Probes.click(bx + 24 + 360 + 10, by + @controls_y + 16)
        Process.sleep(500)
        {x, y} = day_cell(bx, by, 10)
        Probes.click(x, y)
        Process.sleep(400)

        Probes.click_element("create_todo")
        Process.sleep(900)

        {:ok, context}
      end

      then_ "the record carries user tags, the ISO date tag, and the meta date", context do
        tenth = %{Date.utc_today() | day: 10}
        iso = Date.to_iso8601(tenth)

        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Tagged fixture")) do
                   nil ->
                     false

                   todo ->
                     "home" in todo.tags and "urgent" in todo.tags and
                       iso in todo.tags and due_date_of(todo) == tenth
                 end
               end),
               "the created record is missing a spelling: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Tagged fixture")))

        {:ok, context}
      end
    end

    scenario "clicking in shows the vocabulary; typing narrows; clicking adds" do
      when_ "the dialog reopens and the empty tag field is clicked", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        {bx, by} = panel_origin()
        focus_tag_field!(bx, by)
        {:ok, context}
      end

      then_ "the label band is on offer before anything is typed", context do
        {bx, by} = panel_origin()

        # The band's accent border marks the open vocabulary.
        assert eventually(fn ->
                 {:ok, shot} = screenshot("/tmp/spex27_vocab.png")
                 suggestion_panel?(shot, bx + 24, by + @band_y)
               end),
               "clicking into the empty tag field offered no labels"

        {:ok, context}
      end

      when_ "typing narrows and the first suggestion is clicked", context do
        {bx, by} = panel_origin()

        Keyboard.type("urg")
        Process.sleep(400)

        # The first match, pressed by what it is: since T-131 the band's
        # first bubble is "+ new tag urg", so the old press at its top-left
        # corner adds "urg". If narrowing failed, "urgent" is not drawn in
        # the band's first rows and the press raises; the record assertion
        # below still catches "home".
        AppReset.press_element!({:tag_suggestion, "urgent"})
        Process.sleep(400)

        # Straight into the title field — escape here would close the whole
        # dialog, since the tag field still owns the keyboard.
        Probes.click(bx + 24 + 85, by + 92 + 24)
        Process.sleep(300)
        Keyboard.type("Suggestion pick")
        Process.sleep(300)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries exactly the narrowed tag", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Suggestion pick")) do
                   nil -> false
                   todo -> "urgent" in todo.tags and "home" not in todo.tags
                 end
               end),
               "the suggestion click did not add the narrowed tag (or narrowing " <>
                 "is broken and 'home' was still first): " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Suggestion pick")))

        {:ok, context}
      end

      when_ "a chip is removed before creating a third TODO", context do
        Keyboard.type("n")
        Process.sleep(900)
        {bx, by} = panel_origin()
        Keyboard.type("Removed tag")
        Process.sleep(300)
        focus_tag_field!(bx, by)
        Keyboard.type("urgent")
        Process.sleep(250)
        Probes.send_keys("enter", [])
        Process.sleep(400)

        # The chip sits right of the field; clicking it removes the tag.
        Probes.click(bx + 24 + 178 + 20, by + @tags_y + 16)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the removed tag never reaches the record", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Removed tag")) do
                   nil -> false
                   todo -> "urgent" not in todo.tags
                 end
               end),
               "clicking the chip did not remove the tag before creation"

        {:ok, context}
      end
    end

    # QA B-018: a tag typed but not yet Entered sat in plain view in the field
    # and was dropped by Create, and tags cannot be edited afterwards.
    scenario "a tag still being typed when Create is clicked is kept" do
      when_ "a tag is typed, Enter is not pressed, and Create is clicked", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Pending tag")
        focus_tag_field!(bx, by)
        TodoMe.TestHelpers.Keyboard.type("errands")
        Process.sleep(300)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries the typed tag", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Pending tag")) do
                   nil -> false
                   todo -> "errands" in todo.tags
                 end
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Pending tag")))}"

        {:ok, context}
      end
    end

    # QA B-072 / Q-020: every TODO already carries the TODO marker, so a typed
    # `todo` (any of its four spellings) is dropped silently, Entered or left
    # pending; a typed day is kept as the label it was typed as.
    scenario "a typed todo marker is dropped and a typed date is kept" do
      when_ "todo, a date and a label are Entered, and TODO is left pending", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Marker probe")
        focus_tag_field!(bx, by)

        for label <- ["todo", "2026-10-20", "real"] do
          TodoMe.TestHelpers.Keyboard.type(label)
          TodoMe.TestHelpers.Keyboard.chord(:key_enter)
          Process.sleep(300)
        end

        TodoMe.TestHelpers.Keyboard.type("TODO")
        Process.sleep(300)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record keeps its marker, the date and the label, and no typed todo", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Marker probe"))
               end)

        tags = Enum.find(AppReset.todos().all, &(&1.title == "Marker probe")).tags
        assert "#TODO" in tags, "the TODO lost its marker: #{inspect(tags)}"
        assert "2026-10-20" in tags
        assert "real" in tags
        refute "todo" in tags, "the typed todo was saved as a label: #{inspect(tags)}"
        refute "TODO" in tags, "the pending TODO was saved as a label: #{inspect(tags)}"
        {:ok, context}
      end
    end

    # QA B-020: the band could only be clicked. Down did nothing, and Enter
    # added the fragment, so a keyboard user got "urg" beside "urgent".
    scenario "a suggested label can be picked with the keyboard" do
      when_ "a fragment is typed, Down highlights the match, Enter takes it", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Key pick")
        focus_tag_field!(bx, by)
        TodoMe.TestHelpers.Keyboard.type("urg")
        Process.sleep(300)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        TodoMe.TestHelpers.Keyboard.chord(:key_down)
        Process.sleep(200)
        TodoMe.TestHelpers.Keyboard.chord(:key_down)
        Process.sleep(300)
        TodoMe.TestHelpers.Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries the whole label, not the fragment", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Key pick")) do
                   nil -> false
                   todo -> "urgent" in todo.tags and "urg" not in todo.tags
                 end
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Key pick")))}"

        {:ok, context}
      end

      when_ "Down then Up goes back to the typed text before Enter", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Key back")
        focus_tag_field!(bx, by)
        TodoMe.TestHelpers.Keyboard.type("urg")
        Process.sleep(300)
        TodoMe.TestHelpers.Keyboard.chord(:key_down)
        Process.sleep(200)
        TodoMe.TestHelpers.Keyboard.chord(:key_up)
        Process.sleep(300)
        TodoMe.TestHelpers.Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries the fragment as a new label", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Key back")) do
                   nil -> false
                   todo -> "urg" in todo.tags and "urgent" not in todo.tags
                 end
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Key back")))}"

        {:ok, context}
      end
    end

    # QA B-019: chips that did not fit beside the field were skipped, so a
    # tag was saved unseen and could not be removed.
    scenario "tags that overflow the first row are still shown and removable" do
      when_ "seven long tags are added and the last chip is clicked", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Many tags")
        focus_tag_field!(bx, by)

        for n <- 1..7 do
          TodoMe.TestHelpers.Keyboard.type("overflow label #{n}")
          TodoMe.TestHelpers.Keyboard.chord(:key_enter)
          Process.sleep(250)
        end

        # 150px chips: two beside the field, three on the next row, and the
        # seventh second on the third row, 28px apart.
        Probes.click(bx + 24 + 156 + 20, by + @tags_y + 5 + 2 * 28 + 11)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record keeps the six and lost the clicked seventh", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Many tags")) do
                   nil ->
                     false

                   todo ->
                     Enum.all?(1..6, &("overflow label #{&1}" in todo.tags)) and
                       "overflow label 7" not in todo.tags
                 end
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Many tags")))}"

        {:ok, context}
      end
    end

    # QA B-022: a 150px chip drew its whole label and ×, so a long label ran
    # past the chip and the × it showed was outside the chip's hit area.
    # Since B-217 a chip is as wide as its label up to the room beside the
    # field, so the edge is read from the chip's own bounds.
    scenario "a long tag fits its chip, and the × it shows removes it" do
      when_ "a thirty-character tag is added", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Long chip")
        focus_tag_field!(bx, by)
        TodoMe.TestHelpers.Keyboard.type("a fairly long label typed here")
        TodoMe.TestHelpers.Keyboard.chord(:key_enter)
        Process.sleep(400)
        {:ok, Map.put(context, :origin, {bx, by})}
      end

      then_ "nothing of it is drawn past the chip's right edge", context do
        {bx, by} = context.origin
        chip_x = trunc(bx + 24 + 178)
        w = trunc(chip_width!("a fairly long label typed here"))

        # The panel is {38, 40, 51} at night; the label text is near-white.
        refute eventually(
                 fn ->
                   {:ok, shot} = screenshot("/tmp/spex27_long_chip.png")

                   bright_pixels?(
                     shot,
                     (chip_x + w + 4)..(chip_x + w + 90),
                     trunc(by + @tags_y + 8)..trunc(by + @tags_y + 24)
                   )
                 end,
                 1
               ),
               "the long tag's text runs past its #{w}px chip"

        {:ok, Map.put(context, :chip_w, w)}
      end

      when_ "the × at the chip's right end is clicked and the TODO created", context do
        {bx, by} = context.origin
        Probes.click(bx + 24 + 178 + context.chip_w - 12, by + @tags_y + 16)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the long tag was removed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Long chip")) do
                   nil -> false
                   todo -> "a fairly long label typed here" not in todo.tags
                 end
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == "Long chip")))}"

        {:ok, context}
      end
    end
  end

  # Its own test: the journey above is close to ExUnit's 60 s limit.
  spex "Repeats and Esc in the dialog's Tags field",
    description: "a label Entered twice, and Esc with labels showing",
    tags: [:tags] do
    # QA B-138: Enter on a label already chosen did nothing at all, so the
    # text stayed in the field and the next label typed merged into it
    # ("Home" then "Garden" made a "HomeGarden" chip).
    scenario "a label Entered twice clears the field, so the next one is its own" do
      when_ "Home is Entered twice, then Garden, and Create is clicked", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Twice probe")
        focus_tag_field!(bx, by)

        for label <- ["Home", "Home", "Garden"] do
          TodoMe.TestHelpers.Keyboard.type(label)
          TodoMe.TestHelpers.Keyboard.chord(:key_enter)
          Process.sleep(300)
        end

        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record has Home once and Garden, and nothing merged", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Twice probe"))
               end)

        tags = Enum.find(AppReset.todos().all, &(&1.title == "Twice probe")).tags
        labels = Enum.reject(tags, &(&1 in ["#TODO", "TODO", "#todo", "todo"]))
        assert Enum.sort(labels) == ["Garden", "Home"], "labels: #{inspect(labels)}"
        {:ok, context}
      end
    end

    # QA B-139: Esc with labels showing under the Tags field closed the whole
    # dialog; U-003 says Esc closes only the open list.
    scenario "Esc with labels showing closes only them; the dialog stays" do
      when_ "a title is typed, a letter typed in Tags, and Esc pressed", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        TodoMe.TestHelpers.Keyboard.type("Esc band probe")
        focus_tag_field!(bx, by)
        TodoMe.TestHelpers.Keyboard.type("H")
        Process.sleep(400)
        TodoMe.TestHelpers.Keyboard.chord(:key_esc)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the dialog is still open, and Create stores the TODO", context do
        assert AppReset.view().dialog == :new_todo, "the first Esc closed the dialog"
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Esc band probe"))
               end)

        {:ok, context}
      end
    end

    # QA B-144: a label picked from the band by mouse became a chip, but the
    # press had blurred the Tags field, so the next label typed went nowhere.
    scenario "after a pick by mouse the Tags field still types" do
      when_ "a title, a press on the band's first label, then a typed label and Enter",
            context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        Keyboard.type("Mouse pick probe")
        focus_tag_field!(bx, by)
        Process.sleep(300)
        # The first bubble sits at the band's top-left: 6px in, 22px tall.
        Probes.click(bx + 24 + 6 + 20, by + @band_y + 6 + 11)
        Process.sleep(500)
        Keyboard.type("typedafter")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the TODO is stored with the picked label and the typed one", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Mouse pick probe"))
               end),
               "no TODO was created"

        todo = Enum.find(AppReset.todos().all, &(&1.title == "Mouse pick probe"))
        labels = Enum.reject(todo.tags, &(&1 in ["#TODO", "TODO"]))

        assert "typedafter" in labels and length(labels) == 2,
               "labels: #{inspect(labels)}"

        {:ok, context}
      end
    end

    # QA B-145: after the band's Esc, Down walked a band with no labels in
    # it, so Enter added the half-typed "Gar". Down opens a hidden list.
    # Garden is this spex's own label (the Twice scenario above).
    scenario "Down after the band's Esc brings the labels back" do
      when_ "a title, Gar in Tags, Esc, Down, Enter, and Create", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {bx, by} = panel_origin()
        Keyboard.type("Down band probe")
        focus_tag_field!(bx, by)
        Keyboard.type("Gar")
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
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the TODO is stored with Garden, not Gar", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Down band probe"))
               end),
               "no TODO was created"

        todo = Enum.find(AppReset.todos().all, &(&1.title == "Down band probe"))
        labels = Enum.reject(todo.tags, &(&1 in ["#TODO", "TODO"]))
        assert labels == ["Garden"], "labels: #{inspect(labels)}"
        {:ok, context}
      end
    end
  end

  # Screenshots race the render they observe; polling is the honest fix, the
  # same as every store-side wait.
  defp eventually(fun, tries \\ 5) do
    cond do
      fun.() -> true
      tries > 0 -> Process.sleep(300) && eventually(fun, tries - 1)
      true -> false
    end
  end

  defp screenshot(path), do: TodoMe.TestHelpers.Screenshot.take!(path)

  # The chip body: `surface_raised` ({48, 51, 63} at night) somewhere in the chips row.
  defp chip_pixels?(path, x0, y) do
    any_colour?(path, {48, 51, 63}, trunc(x0)..trunc(x0 + 120), (trunc(y) - 4)..(trunc(y) + 4))
  end

  # The label band's accent border under the field. A one-pixel stroke lands
  # on a whole pixel or straddles two depending on the window's height
  # parity, so any clearly-blue blend counts, not one exact colour.
  defp suggestion_panel?(path, x0, y0) do
    accent_line?(path, trunc(x0 + 30)..trunc(x0 + 220), trunc(y0 - 1)..trunc(y0 + 3))
  end

  defp accent_line?(path, x_range, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.any?(Enum.take_every(x_range, 4), fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, _g, b, _rest::binary>> = pixels
        b - r >= 40
      end)
    end)
  end

  # Any near-white pixel (text) in the region, every column.
  defp bright_pixels?(path, x_range, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.any?(x_range, fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        r > 150 and g > 150 and b > 150
      end)
    end)
  end

  defp any_colour?(path, {tr, tg, tb}, x_range, y_range) do
    {width, _height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.any?(Enum.take_every(x_range, 4), fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - tr) < 6 and abs(g - tg) < 6 and abs(b - tb) < 6
      end)
    end)
  end

  # Derived from where the dialog ACTUALLY drew its tag field, not from where
  # arithmetic says it should be: the window the WM grants varies from run to
  # run, and a dialog centred for one height receives clicks computed for
  # another 36px away — which sent "home" into the still-focused title field
  # and then submitted the dialog on enter. The tag field is a named
  # component, so its registered origin is ground truth.
  # Clicks into the tag field until its focus border confirms the focus took.
  # A click that lands while the just-reopened dialog is still settling can
  # be judged before the field's transform is final; a person absorbs that by
  # clicking again, so the spex does too — and asserts it worked, which the
  # bare click never did.
  defp focus_tag_field!(bx, by, tries \\ 3) do
    Probes.click(bx + 24 + 85, by + @tags_y + 16)
    Process.sleep(400)

    focused? =
      eventually(
        fn ->
          {:ok, shot} = screenshot("/tmp/spex27_focus.png")
          # The accent focus border along the field's top edge, parity-proof
          # like `suggestion_panel?/3`.
          accent_line?(
            shot,
            trunc(bx + 30)..trunc(bx + 180),
            trunc(by + @tags_y - 1)..trunc(by + @tags_y + 1)
          )
        end,
        2
      )

    cond do
      focused? -> :ok
      tries > 0 -> focus_tag_field!(bx, by, tries - 1)
      true -> raise "the tag field would not take focus after several clicks"
    end
  end

  defp chip_width!(label) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    chip =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [
          {:tag_remove, label},
          inspect({:tag_remove, label})
        ]
      end) || raise "no chip for #{inspect(label)}"

    bounds = Map.get(chip, "bounds") || Map.get(chip, :bounds)
    Map.get(bounds, "width") || Map.get(bounds, :width)
  end

  defp panel_origin(tries \\ 10) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    tag =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [:tag_field, "tag_field"]
      end)

    bounds = tag && (Map.get(tag, "bounds") || Map.get(tag, :bounds))
    x = bounds && (Map.get(bounds, "left") || Map.get(bounds, :left))
    y = bounds && (Map.get(bounds, "top") || Map.get(bounds, :top))

    cond do
      # On-screen means the dialog has unparked AND the semantic table has
      # caught up — right after a reopen it can still hold the parked origin
      # at -20k, and clicks computed from that go nowhere.
      is_number(x) and x > 0 and y > 0 ->
        {x - 24, y - @tags_y}

      tries > 0 ->
        Process.sleep(200)
        panel_origin(tries - 1)

      true ->
        raise "tag_field never registered on-screen (last: #{inspect({x, y})}) — " <>
                "is the dialog open?"
    end
  end

  # The dialog's due picker sits at panel + (24 + 360, @controls_y); its
  # calendar opens 2px below the 32px control — DatePicker's own layout tables.
  defp day_cell(bx, by, day) do
    first = Date.beginning_of_month(Date.utc_today())
    first_col = rem(Date.day_of_week(first), 7)
    index = first_col + day - 1

    {row, col} = {div(index, 7), rem(index, 7)}
    {bx + 24 + 360 + 10 + col * 32 + 15, by + @controls_y + 34 + 55 + row * 32 + 15}
  end

  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        case Date.from_iso8601(iso) do
          {:ok, date} -> date
          _bad -> nil
        end

      _missing ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil
end
