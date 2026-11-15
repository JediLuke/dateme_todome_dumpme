defmodule TodoMe.LinkBoxHeadingFitsSpex do
  @moduledoc """
  The details editor's `[[` box keeps its heading inside its border when a
  long query matches nothing: "No TODO matches "…"" is shortened inside its
  quotes rather than run out of the box.

  From QA B-266 (shift 20261016-053001): a 44-character `[[` query that
  matched nothing drew its heading about 100 px past the box's right border,
  over the editor behind it. Typed with real key presses; the description is
  pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  # Theme.font_size(:small), the box's type size; its text starts 10 px in.
  @size 12
  @inset 10

  @source "Old idea"
  @query "zzz quarterly review of the garden shed roof"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    b = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    {get.(:left), get.(:top), get.(:width), get.(:height)}
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @size, metrics)
  end

  spex "The [[ box's heading fits",
    description: "a long query that matches nothing keeps the heading inside the box",
    tags: [:links, :edit] do
    scenario "a 44-character [[ query with no match" do
      given_ "the source's description is being edited, the caret at its end", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(300)
        Keyboard.chord(:key_end)
        Process.sleep(200)
        {:ok, context}
      end

      when_ "[[ and a long query that matches nothing are typed", context do
        Keyboard.type(" [[" <> @query)
        {:ok, context}
      end

      then_ "the box says nothing matches, inside its border", context do
        assert AppReset.wait_for_text_matching?(~r/^No TODO matches/),
               "the [[ box gave no \"No TODO matches\" heading"

        heading = Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^No TODO matches/))
        {_left, _top, width, _height} = bounds(:link_pick_box)

        assert @inset + text_width(heading) <= width - 4,
               "#{inspect(heading)} is #{round(text_width(heading))} px from #{@inset} px in, " <>
                 "in a #{round(width)} px box"

        assert heading =~ ~r/^No TODO matches "zzz quarterly.*"$/u,
               "the heading lost the query or its quotes: #{inspect(heading)}"

        {:ok, context}
      end
    end
  end
end
