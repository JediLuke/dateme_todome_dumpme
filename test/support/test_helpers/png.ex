defmodule TodoMe.TestHelpers.Png do
  @moduledoc """
  A minimal PNG decoder for pixel assertions in spex.

  Some product facts only exist as pixels — "the hover colour is not painted
  under the scrollbar", "the thumb is actually grey" — and this machine
  carries no ImageMagick or Pillow. Scenic's screenshots are 8-bit
  truecolor, non-interlaced, which is the only shape this handles; anything
  else raises rather than mis-decoding.

  Returns `{width, height, channels, pixels}` with pixels as one flat binary
  of `width * height * channels` bytes, rows top-to-bottom.
  """

  def decode!(path), do: decode_binary!(File.read!(path))

  @doc """
  The horizontal bands of a decoded image filled with `colour`, as
  `{first_y, last_y}` pairs, top to bottom.

  A line of `y_range` counts when more than half the sample columns `xs`
  are within `tolerance` of `colour` on every channel; a band is a run of at
  least `min_lines` such lines. Both rules are there to keep edges out: a
  glyph's anti-aliased edge matches a lone sample (QA B-177), and a card's
  one-pixel outline can blend to a fill's colour across a whole line (at
  night `line` over `card` comes within 1 of `card_hover`).
  """
  def fill_bands({width, _height, channels, pixels}, {tr, tg, tb}, xs, y_range, opts \\ []) do
    tolerance = Keyword.get(opts, :tolerance, 6)
    min_lines = Keyword.get(opts, :min_lines, 6)
    xs = Enum.to_list(xs)

    y_range
    |> Enum.filter(fn y ->
      hits =
        Enum.count(xs, fn x ->
          {r, g, b} = rgb(pixels, width, channels, x, y)
          abs(r - tr) < tolerance and abs(g - tg) < tolerance and abs(b - tb) < tolerance
        end)

      hits * 2 > length(xs)
    end)
    |> Enum.chunk_while(
      [],
      fn
        y, [] -> {:cont, [y]}
        y, [last | _] = run when y == last + 1 -> {:cont, [y | run]}
        y, run -> {:cont, run, [y]}
      end,
      fn
        [] -> {:cont, []}
        run -> {:cont, run, []}
      end
    )
    |> Enum.filter(&(length(&1) >= min_lines))
    |> Enum.map(&{List.last(&1), hd(&1)})
  end

  @doc "The `{r, g, b}` of a decoded image's pixel at `{x, y}`."
  def pixel({width, _height, channels, pixels}, x, y), do: rgb(pixels, width, channels, x, y)

  defp rgb(pixels, width, channels, x, y) do
    offset = (y * width + x) * channels
    <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
    {r, g, b}
  end

  @doc "Decodes PNG bytes already in hand (`Screenshot.capture!/2`'s)."
  def decode_binary!(data) do
    <<0x89, "PNG\r\n", 0x1A, "\n", rest::binary>> = data

    {meta, idat} = chunks(rest, nil, [])
    {width, height, bit_depth, color_type} = meta

    if bit_depth != 8, do: raise("PNG bit depth #{bit_depth} unsupported")

    channels =
      case color_type do
        0 -> 1
        2 -> 3
        4 -> 2
        6 -> 4
        other -> raise "PNG color type #{other} unsupported"
      end

    raw = :zlib.uncompress(IO.iodata_to_binary(Enum.reverse(idat)))
    {width, height, channels, unfilter(raw, width * channels, channels, height)}
  end

  defp chunks(<<len::32, type::binary-size(4), rest::binary>>, meta, idat) do
    <<chunk::binary-size(^len), _crc::32, tail::binary>> = rest

    case type do
      "IHDR" ->
        <<w::32, h::32, depth, color, _::binary>> = chunk
        chunks(tail, {w, h, depth, color}, idat)

      "IDAT" ->
        chunks(tail, meta, [chunk | idat])

      "IEND" ->
        {meta, idat}

      _other ->
        chunks(tail, meta, idat)
    end
  end

  defp chunks(<<>>, meta, idat), do: {meta, idat}

  defp unfilter(raw, stride, channels, height) do
    zero = :binary.copy(<<0>>, stride)

    {_prev, _rest, out} =
      Enum.reduce(1..height, {zero, raw, []}, fn _row, {prev, rest, acc} ->
        <<filter, line::binary-size(^stride), tail::binary>> = rest
        line = apply_filter(filter, :binary.bin_to_list(line), prev, channels)
        {line, tail, [line | acc]}
      end)

    out |> Enum.reverse() |> IO.iodata_to_binary()
  end

  defp apply_filter(0, line, _prev, _ch), do: :binary.list_to_bin(line)

  defp apply_filter(1, line, _prev, ch) do
    line
    |> Enum.with_index()
    |> Enum.reduce([], fn {byte, index}, acc ->
      left = if index >= ch, do: Enum.at(acc, ch - 1), else: 0
      [rem(byte + left, 256) | acc]
    end)
    |> Enum.reverse()
    |> :binary.list_to_bin()
  end

  defp apply_filter(2, line, prev, _ch) do
    prev_list = :binary.bin_to_list(prev)

    Enum.zip_with(line, prev_list, fn byte, up -> rem(byte + up, 256) end)
    |> :binary.list_to_bin()
  end

  defp apply_filter(3, line, prev, ch) do
    prev_list = :binary.bin_to_list(prev)

    line
    |> Enum.zip(prev_list)
    |> Enum.with_index()
    |> Enum.reduce([], fn {{byte, up}, index}, acc ->
      left = if index >= ch, do: Enum.at(acc, ch - 1), else: 0
      [rem(byte + div(left + up, 2), 256) | acc]
    end)
    |> Enum.reverse()
    |> :binary.list_to_bin()
  end

  defp apply_filter(4, line, prev, ch) do
    prev_list = :binary.bin_to_list(prev)

    line
    |> Enum.zip(prev_list)
    |> Enum.with_index()
    |> Enum.reduce({[], []}, fn {{byte, up}, index}, {acc, ups} ->
      left = if index >= ch, do: Enum.at(acc, ch - 1), else: 0
      up_left = if index >= ch, do: Enum.at(ups, ch - 1), else: 0
      value = rem(byte + paeth(left, up, up_left), 256)
      {[value | acc], [up | ups]}
    end)
    |> elem(0)
    |> Enum.reverse()
    |> :binary.list_to_bin()
  end

  defp paeth(a, b, c) do
    p = a + b - c
    {pa, pb, pc} = {abs(p - a), abs(p - b), abs(p - c)}

    cond do
      pa <= pb and pa <= pc -> a
      pb <= pc -> b
      true -> c
    end
  end
end
