defmodule TodoMe.MoreChipKeepsTypingSpex do
  @moduledoc """
  A press on the New TODO dialog's "+N more" chip leaves the Tags field
  with the keyboard: the label typed next, and its Enter, land there.

  From QA B-373 (shift 20261017-233001, C-04 pass 3): the details editor
  treats a press on "+N more" as a press on its panel and keeps typing
  (B-218), but the dialog's chip fell to its catch-all. The press blurred
  Tags and nothing gave it back, so the next label vanished. Labels typed
  with real key presses and Enter; the chip pressed by mouse; asserted
  against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @labels Enum.map(1..16, &"q256-tag-#{String.pad_leading("#{&1}", 2, "0")}")
  @late "q256-late"
  @title "Spex 256 more chip"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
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

  spex "A press on +N more keeps Tags typing",
    description: "the label typed after pressing the count chip is saved",
    tags: [:create, :tags, :focus] do
    scenario "sixteen labels, the count chip pressed, one more label typed" do
      given_ "the New TODO dialog with a title", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        Process.sleep(200)
        Keyboard.type(@title)
        {:ok, context}
      end

      when_ "sixteen labels are typed into Tags, each with Enter", context do
        AppReset.focus_field!(:tag_field)

        for label <- @labels do
          Keyboard.type(label)
          Keyboard.chord(:key_enter)
          Process.sleep(150)
        end

        Process.sleep(500)

        assert Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^\+\d+ more$/)),
               "no +N more chip: #{inspect(ScenicMcp.Query.rendered_text_list())}"

        {:ok, context}
      end

      when_ "the +N more chip is pressed and one more label typed with Enter", context do
        chip = bounds!(:tag_more)
        Probes.click(round(chip.left + chip.width / 2), round(chip.top + chip.height / 2))
        Process.sleep(600)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the press closed the dialog"
        Keyboard.type(@late)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries the late label as well as the sixteen", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @title and [@late | @labels] -- &1.tags == [])
                 )
               end),
               "no #{inspect(@title)} with #{inspect(@late)} and all sixteen labels: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end
    end
  end
end
