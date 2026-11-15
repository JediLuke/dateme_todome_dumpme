defmodule TodoMe.DateTilesThinFrameSpex do
  @moduledoc """
  The details pane's Created/Modified/Due/Planned tiles are framed like the
  pane's other boxes, with their two lines centred in the tile.

  From QA B-375 (shift 20261018-000001): `RoundedTile` hard-coded a 3 px
  black stroke, the one heavy black outline in a theme of thin grey borders,
  and set the label and value about 12 px from the tile's top and 20 px from
  its foot.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Screenshot}

  @title "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp pixel({width, _height, channels, pixels}, {x, y}) do
    offset = (round(y) * width + round(x)) * channels
    <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
    {r, g, b}
  end

  defp sum({r, g, b}), do: r + g + b

  # Tight: the tile's fill is the pane's own colour, and a 1 px border
  # antialiased over two rows is only a few levels off it.
  defp near?({r1, g1, b1}, {r2, g2, b2}),
    do: abs(r1 - r2) <= 3 and abs(g1 - g2) <= 3 and abs(b1 - b2) <= 3

  # The first y from `y` in steps of `step` whose pixel at `x` is not `fill`:
  # the tile's frame, which must come within its 56 px height.
  defp edge(png, x, y, step, fill, left \\ 60)
  defp edge(_png, x, y, _step, _fill, 0), do: raise("no tile frame near #{inspect({x, y})}")

  defp edge(png, x, y, step, fill, left) do
    if near?(pixel(png, {x, y}), fill),
      do: edge(png, x, y + step, step, fill, left - 1),
      else: y
  end

  defp edge_x(png, x, y, fill),
    do: Enum.find(x..(x + 600), &(not near?(pixel(png, {&1, y}), fill)))

  spex "The details pane's date tiles have a thin frame and centred text",
    description: "no black frame, and as much room above the two lines as below",
    tags: [:details, :dates, :visual] do
    scenario "\"#{@title}\" open: its Created tile" do
      given_ "\"#{@title}\" open in the details pane", context do
        AppReset.reset!()
        AppReset.click_todo!(@title)
        Process.sleep(800)

        # The Status control is 170 × 32 at pane-local (20, 164), and the
        # tiles are 56 px tall at (20, 84): the first tile shares its left
        # edge and ends 24 px above it. hover_element/1 gives its centre.
        {:ok, %{position: %{x: cx, y: cy}}} =
          ScenicMcp.Tools.hover_element(%{"element_id" => "status_select"})

        {:ok, Map.merge(context, %{left: round(cx - 85), top: round(cy - 96)})}
      end

      when_ "the screen is captured", context do
        {:ok, path} = Screenshot.take!("/tmp/spex259_tiles.png", 100)
        {:ok, Map.put(context, :png, TodoMe.TestHelpers.Png.decode!(path))}
      end

      then_ "the tile's frame is one thin line, no darker than the pane", context do
        %{png: png, left: left, top: top} = context
        # 12 px in, past the rounded corner and left of the centred text.
        x = left + 12
        fill = pixel(png, {x, top + 6})
        # The pane's own fill, in its 20 px padding left of the tile.
        pane = pixel(png, {left - 8, top + 28})

        for {step, side} <- [{-1, "top"}, {1, "foot"}] do
          y = edge(png, x, top + 6 + step, step, fill)

          frame =
            Stream.iterate(y, &(&1 + step))
            |> Enum.take(10)
            |> Enum.take_while(&(not near?(pixel(png, {x, &1}), pane)))

          assert length(frame) <= 2,
                 "the tile's #{side} frame is #{length(frame)} px thick at x=#{x}: " <>
                   inspect(Enum.map(frame, &pixel(png, {x, &1})))

          for row <- frame do
            assert sum(pixel(png, {x, row})) >= sum(pane) - 10,
                   "the tile's #{side} frame at #{inspect({x, row})} is " <>
                     "#{inspect(pixel(png, {x, row}))}, darker than the pane " <>
                     "#{inspect(pane)}: a black outline"
          end
        end

        {:ok, context}
      end

      and_ "the label and value sit in the middle of the tile", context do
        %{png: png, left: left, top: top} = context
        x = left + 12
        fill = pixel(png, {x, top + 6})
        upper = edge(png, x, top + 6, -1, fill) + 1
        lower = edge(png, x, top + 6, 1, fill) - 1
        tile_right = edge_x(png, x, top + 6, fill)

        lit =
          for y <- upper..lower,
              Enum.any?(
                (x + 4)..(tile_right - 8)//1,
                &(sum(pixel(png, {&1, y})) > sum(fill) + 200)
              ),
              do: y

        assert lit != [], "no text drawn in the tile between y #{upper} and #{lower}"
        above = Enum.min(lit) - upper
        below = lower - Enum.max(lit)

        assert abs(above - below) <= 4,
               "the tile's text has #{above} px above it and #{below} px below " <>
                 "(rows #{upper}..#{lower}, text #{Enum.min(lit)}..#{Enum.max(lit)})"

        {:ok, context}
      end
    end
  end
end
