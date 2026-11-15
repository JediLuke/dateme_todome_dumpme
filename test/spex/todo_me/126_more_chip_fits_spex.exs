defmodule TodoMe.MoreChipFitsSpex do
  @moduledoc """
  The New TODO dialog's "+N more" chip is as tight around its text as the
  chosen chips beside it, a press on it loses nothing, and Create saves
  every label, the counted ones too.

  From QA B-218 (shift 20261015-141002): B-217 measured the chosen chips,
  but "+N more" kept the 8 px-a-character estimate, so its text sat 8 px
  from the left edge and about 20 px from the right. Labels typed with real
  key presses and Enter; the chip pressed by mouse; asserted against the
  store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @labels Enum.map(1..16, &"qa-tag-#{String.pad_leading("#{&1}", 2, "0")}")
  @title "Sixteen labels"
  # Theme.font_size(:small); a chip's text starts 8 px into its rect.
  @size 12
  @inset 8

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

        %{
          left: Map.get(b, "left") || Map.get(b, :left),
          top: Map.get(b, "top") || Map.get(b, :top),
          width: Map.get(b, "width") || Map.get(b, :width),
          height: Map.get(b, "height") || Map.get(b, :height)
        }
      end
    end) || raise "no element #{inspect(wanted)} on screen"
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  spex "The +N more chip fits its text",
    description: "sixteen chosen labels overflow three rows; the count chip is tight",
    tags: [:create, :tags] do
    scenario "sixteen labels typed into the New TODO dialog" do
      given_ "the New TODO dialog", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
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
        {:ok, context}
      end

      then_ "a +N more chip counts the rest, with even room either side", context do
        more =
          Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^\+\d+ more$/)) ||
            flunk("no +N more chip: #{inspect(ScenicMcp.Query.rendered_text_list())}")

        chip = bounds!(:tag_more)
        right = chip.width - @inset - text_width(more)

        assert right >= 0, "#{more} runs out of its #{round(chip.width)} px chip"

        assert right <= @inset + 2,
               "#{more} has #{@inset} px on its left and #{round(right)} px on its right"

        {:ok, Map.put(context, :more, chip)}
      end

      when_ "the +N more chip is pressed, a title typed and Create pressed", context do
        chip = context.more
        Probes.click(round(chip.left + chip.width / 2), round(chip.top + chip.height / 2))
        Process.sleep(600)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the press closed the dialog"
        AppReset.focus_field!(:title_field)
        Keyboard.type(@title)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries all sixteen labels", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and @labels -- &1.tags == []))
               end),
               "no #{inspect(@title)} with all sixteen labels: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end
    end
  end
end
