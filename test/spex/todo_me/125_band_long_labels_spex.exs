defmodule TodoMe.BandLongLabelsSpex do
  @moduledoc """
  Two existing labels that share a long prefix read differently in the New
  TODO dialog's label band, and pressing one adds that one.

  From QA B-216 (shift 20261015-134001): the band drew every suggestion at
  most 150 px wide, the cap meant for chosen chips beside the field, so a
  label was cut after about 16 characters even with 500 px of band free.
  `release-2026-q4-backend-api` and `release-2026-q4-backend-ui` were the
  same bubble twice. The chosen chips beside the field had the same cap
  (B-217). Typed with real key presses; bubbles and chips are pressed by
  mouse; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @api "release-2026-q4-backend-api"
  @ui "release-2026-q4-backend-ui"
  @title "Ship the new screens"
  @title2 "Ship the API only"
  # Theme.font_size(:small), the band's type size; a bubble's text starts
  # 8 px into its rect.
  @size 12
  @inset 8

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    TodoStore.create_todo(%{title: "API holder", description: "", tags: [@api]})
    TodoStore.create_todo(%{title: "UI holder", description: "", tags: [@ui]})

    assert AppReset.wait_for_todos(fn todos ->
             Enum.count(todos.all, &(&1.title in ["API holder", "UI holder"])) == 2
           end),
           "the labelled TODOs were never created"

    :ok
  end

  defp bounds!(wanted) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if id == wanted or id == inspect(wanted) do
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

  spex "Long labels read whole in the label band",
    description: "two labels sharing a 23-character prefix are two different bubbles",
    tags: [:create, :tags] do
    scenario "`rel` offers both release labels" do
      given_ "the New TODO dialog", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        {:ok, context}
      end

      when_ "`rel` is typed in the Tags field", context do
        AppReset.focus_field!(:tag_field)
        Keyboard.type("rel")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "each bubble is wide enough for its whole label", context do
        # The list rows behind the dialog draw both labels uncut, so the text
        # alone proves nothing: the bubble's own width has to hold it.
        for label <- [@api, @ui] do
          bubble = bounds!({:tag_suggestion, label})

          assert @inset + text_width(label) <= bubble.width,
                 "#{label} needs #{round(@inset + text_width(label))} px; " <>
                   "its bubble is #{round(bubble.width)} px"
        end

        refute Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^release-2026.*…$/)),
               "a release label is still cut"

        {:ok, context}
      end

      when_ "the -ui bubble is pressed, a title typed and Create pressed", context do
        bubble = bounds!({:tag_suggestion, @ui})
        Probes.click(round(bubble.left + bubble.width / 2), round(bubble.top + bubble.height / 2))
        Process.sleep(600)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@title)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries the -ui label, not the -api one", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @title and @ui in &1.tags and @api not in &1.tags)
                 )
               end),
               "no #{inspect(@title)} labelled #{@ui}: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end
    end

    scenario "both release labels chosen, beside the field" do
      given_ "the New TODO dialog with `rel` typed in Tags", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        AppReset.focus_field!(:tag_field)
        Keyboard.type("rel")
        Process.sleep(600)
        {:ok, context}
      end

      when_ "the -api bubble, then the -ui bubble, is pressed", context do
        for label <- [@api, @ui] do
          bubble = bounds!({:tag_suggestion, label})

          Probes.click(
            round(bubble.left + bubble.width / 2),
            round(bubble.top + bubble.height / 2)
          )

          Process.sleep(600)
        end

        {:ok, context}
      end

      then_ "each chosen chip is wide enough for its whole label and its x", context do
        # QA B-217: both were 150 px, `release-2026-q4… x` twice.
        for label <- [@api, @ui] do
          chip = bounds!({:tag_remove, label})

          assert @inset + text_width(label <> " x") <= chip.width,
                 "#{label} x needs #{round(@inset + text_width(label <> " x"))} px; " <>
                   "its chip is #{round(chip.width)} px"
        end

        refute Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^release-2026.*…/)),
               "a chosen release label is still cut"

        {:ok, context}
      end

      when_ "the -ui chip is pressed, a title typed and Create pressed", context do
        chip = bounds!({:tag_remove, @ui})
        Probes.click(round(chip.left + chip.width / 2), round(chip.top + chip.height / 2))
        Process.sleep(600)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@title2)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO kept -api and dropped -ui", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @title2 and @api in &1.tags and @ui not in &1.tags)
                 )
               end),
               "no #{inspect(@title2)} labelled #{@api} alone: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title2)))

        {:ok, context}
      end
    end
  end
end
