defmodule TodoMe.BandKeepsARowShortWindowSpex do
  @moduledoc """
  In an 800×500 window, the New TODO dialog's label band still shows a
  whole row of labels when the chosen labels fill three chip rows, and a
  label pressed there is saved.

  From QA B-372 (shift 20261017-231001): a short window takes up to 28 px
  out of the band (B-025), and each chip row below the first takes 28 more
  (B-019). With three rows the band was 8 px tall: a sliver of the first
  label row, so the labels already in the memex could not be seen or
  found. Labels typed with real key presses and Enter; the band's label
  pressed by mouse; asserted against the screen's geometry, then the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @width 800
  @height 500
  @labels Enum.map(1..14, &"q255-#{String.pad_leading("#{&1}", 2, "0")}")
  @existing "gardening"
  @title "Spex 255 band row"
  # A label bubble is 22 px; the band is 6 + n rows of 26 tall, whole rows
  # only (T-131 A2, new-todo spec ticket 5 (e)): 6 above a bubble, 4 below.
  @label_h 22
  @row 26
  @one_row 6 + @row

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  # The editor's band in the details pane registers `:tag_band` too, and
  # the viewport's semantic table only ever inserts: a lookup by id alone
  # can return the pane's band, left by an earlier spex, rather than this
  # dialog's (QA B-412). So read both entries from the dialog's own scene:
  # the scene that last registered `:create_todo`, which only the dialog
  # draws. Their bounds share that scene's coordinates.
  defp dialog_scene! do
    {:ok, vp} = ScenicMcp.Tools.viewport_info()

    case :ets.lookup(vp.semantic_index, :create_todo) do
      [{:create_todo, {scene, :create_todo}}] -> {vp, scene}
      other -> flunk("the New TODO dialog has no Create button registered: #{inspect(other)}")
    end
  end

  # Forget the dialog's band and labels, so what the then_ reads was
  # registered by the render that drew them now, not by an earlier one.
  defp forget_band!({vp, scene}) do
    :ets.match_delete(vp.semantic_table, {{scene, :tag_band}, :_})
    :ets.match_delete(vp.semantic_table, {{scene, {:tag_suggestion, :_}}, :_})
    :ok
  end

  defp scene_bounds!({vp, scene}, id) do
    case :ets.lookup(vp.semantic_table, {scene, id}) do
      [{_key, %{screen_bounds: b}}] -> b
      [] -> flunk("the dialog drew no #{inspect(id)} after \"gard\"")
    end
  end

  defp to_screen({vp, scene}, point) do
    case GenServer.call(vp.pid, {:fetch_scene_tx, scene}) do
      {:ok, tx} -> Scenic.Math.Matrix.project_vector(tx, point)
      {:error, :not_found} -> point
    end
  end

  spex "The label band in a short window",
    description: "three chip rows at 800×500 leave the band a whole row of labels",
    tags: [:dialog, :resize, :tags] do
    scenario "fourteen labels chosen at 800×500, then a memex label found and pressed" do
      given_ "an 800×500 window, a memex label, and the New TODO dialog opened by mouse",
             context do
        ViewportResizer.resize(@width, @height)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.write_as_another_client!("Old idea", "spex 255", [@existing])
        assert AppReset.wait_for_text?("Water the plants")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_on_screen?([:tag_field])
        Process.sleep(300)
        {:ok, context}
      end

      when_ "fourteen labels are typed into Tags, each with Enter, then \"gard\"", context do
        AppReset.focus_field!(:tag_field)
        Process.sleep(200)

        for label <- @labels do
          Keyboard.type(label)
          Keyboard.chord(:key_enter)
          Process.sleep(150)
        end

        dialog = dialog_scene!()
        forget_band!(dialog)
        Keyboard.type("gard")
        Process.sleep(600)
        {:ok, Map.put(context, :dialog, dialog)}
      end

      then_ "the band is tall enough for a row of labels, and shows the memex's", context do
        band = scene_bounds!(context.dialog, :tag_band)

        assert band.height >= @one_row,
               "the label band is #{round(band.height)} px tall, too short for one " <>
                 "#{@one_row} px row of labels"

        assert rem(round(band.height) - 6, @row) == 0,
               "the label band is #{round(band.height)} px tall, not 6 + whole " <>
                 "#{@row} px rows: the next row's tops show under its edge"

        {top, bottom} = {band.top, band.top + band.height}
        label = scene_bounds!(context.dialog, {:tag_suggestion, @existing})
        y = label.top + label.height / 2

        assert y - @label_h / 2 >= top and y + @label_h / 2 <= bottom,
               "#{inspect(@existing)} spans y=#{round(y - @label_h / 2)}.." <>
                 "#{round(y + @label_h / 2)}, outside the band's y=#{round(top)}..#{round(bottom)}"

        {x, y} = to_screen(context.dialog, {label.left + label.width / 2, y})
        {:ok, Map.put(context, :label, {x, y})}
      end

      when_ "the label is pressed, a title typed and Create pressed", context do
        {x, y} = context.label
        Probes.click(round(x), round(y))
        Process.sleep(600)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the press closed the dialog"
        AppReset.click_element_at!(:title_field)
        Process.sleep(300)
        Keyboard.type(@title)
        Process.sleep(300)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the new TODO carries the memex label and all fourteen typed", context do
        wanted = [@existing | @labels]

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and wanted -- &1.tags == []))
               end),
               "no #{inspect(@title)} with every label: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @title)))

        {:ok, context}
      end
    end
  end
end
