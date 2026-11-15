defmodule TodoMe.PickerCaretBlinksOnceSpex do
  @moduledoc """
  The pane's "+ blocked by…" caret blinks at its own steady rate however
  often the pane has been opened and the window resized.

  From QA B-340 (shift 20261017-110001): contrib's TextField starts a
  caret-blink timer in `init/3` and never stops the last, and Scenic re-runs
  `init/3` whenever a host hands the field a changed param. The pane changed
  its pickers' params on every open from closed and every resize, so the
  timers stacked: 27 caret flips in 2 s instead of 4, the caret all but
  invisible, and the timers never stopped.

  Black-box: the field is filmed, and its pixels may change no more often
  than one 500 ms blink allows.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, Png, ViewportResizer}

  @title "Water the plants"
  @film_ms 3_000
  @xgrab Path.expand("qa/lib/xgrab.py")
  @window "TodoMe (test)"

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

  # The field's origin on screen: a component registers zero-size bounds
  # there, and pane elements register pane-local ones.
  defp origin!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {round(x), round(y)}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # The field's left 150 × 32 px, the caret's stretch in an empty field.
  defp crop({width, _height, channels, pixels}, {x, y}) do
    for row <- y..(y + 31), into: <<>> do
      binary_part(pixels, (row * width + x) * channels, 150 * channels)
    end
  end

  spex "The blocked by… caret blinks once per 500 ms after many opens and resizes",
    description: "pane opens and resizes stack no extra blink timers",
    tags: [:details, :links, :resize, :visual] do
    scenario "five opens from closed, two resizes, then the field filmed for 3 s" do
      given_ "\"#{@title}\" opened five times and the window resized twice", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_200)
        AppReset.reset!()

        for _ <- 1..5 do
          AppReset.click_todo!(@title)
          Process.sleep(500)
          Keyboard.chord(:key_esc)
          Process.sleep(400)
        end

        AppReset.click_todo!(@title)
        Process.sleep(500)
        ViewportResizer.resize(1100, 720)
        Process.sleep(1_200)
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_200)
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        AppReset.click_element_at!(:blocker_pick_field)
        Process.sleep(600)
        {:ok, Map.put(context, :origin, origin!(:blocker_pick_field))}
      end

      when_ "the field is filmed for #{@film_ms} ms", context do
        start = System.monotonic_time(:millisecond)

        paths =
          Stream.iterate(0, &(&1 + 1))
          |> Enum.reduce_while([], fn i, acc ->
            if System.monotonic_time(:millisecond) - start >= @film_ms do
              {:halt, Enum.reverse(acc)}
            else
              path = "/tmp/spex229_#{i}.png"
              # The driver's own capture is black on Xvfb (QA B-006) and
              # times out back to back; an X grab takes ~100 ms.
              {_out, 0} =
                System.cmd("python3", [@xgrab, System.get_env("DISPLAY"), path, @window],
                  stderr_to_stdout: true
                )

              {:cont, [path | acc]}
            end
          end)

        elapsed = System.monotonic_time(:millisecond) - start
        {:ok, Map.merge(context, %{paths: paths, elapsed: elapsed})}
      end

      then_ "the caret's pixels change no more often than one blink allows", context do
        frames =
          for path <- context.paths,
              png = Png.decode!(path),
              strip = crop(png, context.origin),
              strip != :binary.copy(<<0>>, byte_size(strip)),
              do: strip

        changes =
          frames |> Enum.chunk_every(2, 1, :discard) |> Enum.count(fn [a, b] -> a != b end)

        allowed = div(context.elapsed, 500) + 2

        assert length(frames) >= 8,
               "only #{length(frames)} usable frames in #{context.elapsed} ms"

        # It blinks at all: the film is of the caret.
        assert changes >= 2, "the field never changed in #{length(frames)} frames"

        assert changes <= allowed,
               "the field changed #{changes} times in #{length(frames)} frames over " <>
                 "#{context.elapsed} ms; one 500 ms blink allows #{allowed}"

        {:ok, context}
      end
    end
  end
end
