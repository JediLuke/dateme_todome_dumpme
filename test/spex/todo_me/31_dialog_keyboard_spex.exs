defmodule TodoMe.DialogKeyboardSpex do
  @moduledoc """
  The New TODO dialog as a modal with a keyboard: Tab and Shift+Tab walk the
  fields, the label band waits for the tags field, and the list underneath
  ignores the pointer.

  From the 2026-09-26 hand-QA: "I can see my mouse hover highlighting over
  lines in the todo list in the background", "the labels popup shouldn't
  show up until we actually enter that labels box", "tab and shift+tab need
  to work".

  Pixels are compared, not matched: the scrim blends whatever is under it,
  so "no hover" is asserted as "the row looks the same whether or not the
  pointer is over it", which holds whatever the colours are.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, Png}

  @tags_y 288
  @band_y 326

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()

    # A vocabulary to offer, so "the band did not open" means something.
    TodoStore.create_todo(%{title: "Labelled fixture", description: "", tags: ["alpha", "beta"]})
    TodoStore.sync()

    unless AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == "Labelled fixture"))
           end),
           do: raise("the labelled fixture never reached the snapshot")

    :ok
  end

  spex "Dialog keyboard and modality",
    description: "tab order, a band that waits for its field, a list that ignores the pointer",
    tags: [:journey, :dialog] do
    scenario "the label band waits for the tags field" do
      when_ "the dialog is opened and nothing else touched", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        {:ok, context}
      end

      then_ "no label band is showing", context do
        {bx, by} = panel_origin()
        {:ok, shot} = screenshot("/tmp/spex31_closed_band.png")

        refute band_open?(shot, bx, by),
               "the label band opened under a dialog nobody has typed into"

        {:ok, context}
      end

      when_ "tab is pressed twice to reach the tags field", context do
        Probes.send_keys("tab", [])
        Process.sleep(250)
        Probes.send_keys("tab", [])
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the band is on offer", context do
        {bx, by} = panel_origin()

        assert eventually(fn ->
                 {:ok, shot} = screenshot("/tmp/spex31_open_band.png")
                 band_open?(shot, bx, by)
               end),
               "tabbing into the tags field did not open the label band"

        {:ok, context}
      end
    end

    scenario "tab and shift+tab walk the fields" do
      when_ "a TODO is typed using only the keyboard to move between fields", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        Keyboard.type("Tab fixture")
        Process.sleep(250)
        Probes.send_keys("tab", [])
        Process.sleep(250)
        Keyboard.type("described")
        Process.sleep(250)
        Probes.send_keys("tab", [])
        Process.sleep(250)
        Keyboard.type("tabbed")
        Process.sleep(250)
        Probes.send_keys("enter", [])
        Process.sleep(350)
        Probes.send_keys("tab", [:shift])
        Process.sleep(250)
        Keyboard.type(" more")
        Process.sleep(250)

        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "each field got its own text, with no tab characters", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Tab fixture")) do
                   nil -> false
                   todo -> todo.data == "described more" and "tabbed" in todo.tags
                 end
               end),
               "tab did not move the keyboard between fields: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Tab fixture")))

        todo = AppReset.todo!("Tab fixture")
        refute String.contains?(todo.title, "\t")
        refute String.contains?(todo.data, "\t")
        {:ok, context}
      end
    end

    scenario "the label band scrolls when the vocabulary overflows it" do
      when_ "thirty more labels exist and the band is scrolled two rows", context do
        # Six bubbles fit a row and three rows fit the band; thirty labels
        # need five rows, so two of them start out of sight.
        labels = Enum.map(1..30, &"label#{String.pad_leading(Integer.to_string(&1), 2, "0")}")
        TodoStore.create_todo(%{title: "Many labels", description: "", tags: labels})
        TodoStore.sync()

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Many labels"))
               end)

        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Keyboard.type("Scrolled pick")
        Process.sleep(250)
        Probes.send_keys("tab", [])
        Process.sleep(250)
        Probes.send_keys("tab", [])
        Process.sleep(400)

        {bx, by} = panel_origin()

        assert eventually(fn ->
                 {:ok, shot} = screenshot("/tmp/spex31_scroll_band.png")
                 band_open?(shot, bx, by)
               end)

        # The wheel over the band, two notches down.
        Probes.send_scroll(0, -2, bx + 24 + 200, by + @band_y + 40)
        Process.sleep(400)

        # Whatever bubble now sits top-left is clicked. Before the scroll it
        # was "alpha", the first label alphabetically.
        Probes.click(bx + 24 + 6 + 20, by + @band_y + 6 + 11)
        Process.sleep(400)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries a label that was out of sight before the scroll", context do
        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.title == "Scrolled pick")) do
                   nil -> false
                   todo -> Enum.any?(todo.tags, &String.starts_with?(&1, "label"))
                 end
               end),
               "scrolling the band and clicking its first bubble added no label: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Scrolled pick")))

        todo = AppReset.todo!("Scrolled pick")

        refute "alpha" in todo.tags,
               "the band did not scroll: the top-left bubble was still the first label"

        {:ok, context}
      end
    end

    scenario "the list ignores the pointer while the dialog is up" do
      when_ "the dialog is open and the pointer crosses two list rows", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        # Rows start under the band (52px; no title bar since T-95 part 2) and are 56px
        # tall; the panel is centred, so x = 200 is clear of it.
        Probes.send_mouse_move(200, 52 + 56 + 28)
        Process.sleep(400)
        {:ok, over_first} = screenshot("/tmp/spex31_hover_a.png")
        Probes.send_mouse_move(200, 52 + 56 * 3 + 28)
        Process.sleep(400)
        {:ok, over_third} = screenshot("/tmp/spex31_hover_b.png")

        {:ok, Map.merge(context, %{over_first: over_first, over_third: over_third})}
      end

      then_ "the rows look the same whichever one is under the pointer", context do
        first_row = (52 + 56)..(52 + 56 * 2 - 1)

        assert band_bytes(context.over_first, 100..500, first_row) ==
                 band_bytes(context.over_third, 100..500, first_row),
               "a list row changed as the pointer moved over it behind the dialog"

        Probes.send_keys("escape", [])
        Process.sleep(300)
        {:ok, context}
      end
    end
  end

  # ── helpers ───────────────────────────────────────────────────────────────

  defp eventually(fun, tries \\ 5) do
    cond do
      fun.() -> true
      tries > 0 -> Process.sleep(300) && eventually(fun, tries - 1)
      true -> false
    end
  end

  defp screenshot(path), do: TodoMe.TestHelpers.Screenshot.take!(path)

  # The band's accent border along its top edge. A one-pixel stroke lands on
  # a whole pixel or straddles two depending on the window's height parity,
  # so the probe accepts any blend that is clearly the accent's blue rather
  # than one exact colour.
  defp band_open?(path, bx, by) do
    accent_line?(
      path,
      trunc(bx + 30)..trunc(bx + 200),
      trunc(by + @band_y - 1)..trunc(by + @band_y + 3)
    )
  end

  defp accent_line?(path, x_range, y_range) do
    {width, _height, channels, pixels} = Png.decode!(path)

    Enum.any?(y_range, fn y ->
      Enum.any?(Enum.take_every(x_range, 4), fn x ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, _g, b, _rest::binary>> = pixels
        b - r >= 40
      end)
    end)
  end

  # The raw bytes of a rectangle, for comparing two screenshots.
  defp band_bytes(path, x_range, y_range) do
    {width, _height, channels, pixels} = Png.decode!(path)
    x0 = Enum.min(x_range)
    len = (Enum.max(x_range) - x0 + 1) * channels

    Enum.map(y_range, fn y ->
      offset = (y * width + x0) * channels
      binary_part(pixels, offset, len)
    end)
  end

  # Where the dialog actually drew its tag field, as spex 27 does it.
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
      is_number(x) and x > 0 and y > 0 -> {x - 24, y - @tags_y}
      tries > 0 -> Process.sleep(200) && panel_origin(tries - 1)
      true -> raise "tag_field never registered on-screen — is the dialog open?"
    end
  end
end
