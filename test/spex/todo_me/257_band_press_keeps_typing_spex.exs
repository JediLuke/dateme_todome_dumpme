defmodule TodoMe.BandPressKeepsTypingSpex do
  @moduledoc """
  A press on the empty space of the New TODO dialog's label band leaves
  the Tags field with the keyboard: the label typed next, and its Enter,
  land there.

  From QA B-374 (shift 20261017-233001): the band's rect takes a press so
  nothing under it does (B-142), but no host handled it. The press blurred
  Tags, closed the band, and nothing gave the keyboard back, so the next
  label vanished. Typed with real key presses and Enter; the band pressed
  by mouse, 4 px inside its corner, where the 6 px margin keeps every
  label bubble away; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @late "q257-late"
  @title "Spex 257 band press"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    # A label in the memex, so the band has something to offer.
    MemexSeeder.write_as_another_client!("Old idea", "spex 257", ["gardening"])
    :ok
  end

  defp bounds!(wanted) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if id in [wanted, inspect(wanted), to_string(wanted)] do
        b = Map.get(element, "bounds") || Map.get(element, :bounds)
        get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
        %{left: get.(:left), top: get.(:top), width: get.(:width), height: get.(:height)}
      end
    end) || flunk("no element #{inspect(wanted)} on screen")
  end

  spex "A press on the label band's empty space keeps Tags typing",
    description: "the label typed after pressing between the band's bubbles is saved",
    tags: [:create, :tags, :focus] do
    scenario "Tags pressed, the band's corner pressed, a label typed" do
      given_ "the New TODO dialog with a title and the label band open", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        Process.sleep(200)
        Keyboard.type(@title)
        AppReset.focus_field!(:tag_field)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "the band's empty corner is pressed and a label typed with Enter", context do
        band = bounds!(:tag_band)
        Probes.click(round(band.left + band.width - 4), round(band.top + band.height - 4))
        Process.sleep(600)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the press closed the dialog"
        Keyboard.type(@late)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries the label typed after the press", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and @late in &1.tags))
               end),
               "no #{inspect(@title)} with #{inspect(@late)}: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end
    end
  end
end
