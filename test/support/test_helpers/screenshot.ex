defmodule TodoMe.TestHelpers.Screenshot do
  @moduledoc """
  The one way spex take a screenshot for pixel assertions.

  Scenic's driver screenshot reads the GL front buffer. Under Xvfb with
  Mesa's software renderer that buffer reads back black, although the window
  renders correctly — so on a virtual display (the QA loop's `:77`) every
  pixel assertion would be checked against black. When the driver's image is
  blank and there is an X display, this grabs the window from the X server
  instead (`qa/lib/xgrab.py`), which shows exactly what is on screen. On a
  real desktop the driver image is used as it always was.
  """

  alias TodoMe.TestHelpers.Png

  @window_title "TodoMe (test)"

  @doc """
  Captures the window to `path` and returns `{:ok, path}`.

  Two captures with settles: the first after a burst of drawing can come
  back black, and the write has been seen to race an immediate read.
  """
  def take!(path, settle \\ 300) do
    ScenicMcp.Tools.take_screenshot(%{"filename" => path})
    Process.sleep(settle)
    {:ok, %{path: path}} = ScenicMcp.Tools.take_screenshot(%{"filename" => path})
    Process.sleep(settle)

    await_whole!(path, fn -> ScenicMcp.Tools.take_screenshot(%{"filename" => path}) end)

    if blank?(path) do
      x_grab!(path)
      await_whole!(path, fn -> x_grab!(path) end)
    end

    {:ok, path}
  end

  @doc """
  Waits up to `wait_ms` for `path` to hold a whole PNG, calls `reshoot` once
  if it never does and waits again, then raises with the path and its size.

  The driver writes the file after the call that asks for it returns, so
  under load a read can meet it empty or cut (spex 340's red at a 1-minute
  load of about 20 decoded `""`). Nothing here decodes a half-written file.
  """
  def await_whole!(path, reshoot, wait_ms \\ 2_000) do
    cond do
      poll_whole(path, wait_ms) ->
        :ok

      (
        reshoot.()
        poll_whole(path, wait_ms)
      ) ->
        :ok

      true ->
        size =
          case File.stat(path) do
            {:ok, %{size: size}} -> "#{size} bytes"
            {:error, reason} -> inspect(reason)
          end

        raise "screenshot #{path} is not a whole PNG after #{2 * wait_ms} ms and a second shot (#{size})"
    end
  end

  @doc """
  Whether `path` holds a whole PNG: the signature first and the IEND chunk
  last. An empty file, a missing one or one cut short is not.
  """
  def whole_png?(path) do
    case File.read(path) do
      {:ok, <<0x89, "PNG\r\n", 0x1A, "\n", _::binary>> = data} when byte_size(data) >= 20 ->
        binary_part(data, byte_size(data) - 12, 12) ==
          <<0::32, "IEND", 0xAE, 0x42, 0x60, 0x82>>

      _ ->
        false
    end
  end

  defp poll_whole(path, wait_ms),
    do: poll_until(path, System.monotonic_time(:millisecond) + wait_ms)

  defp poll_until(path, deadline) do
    cond do
      whole_png?(path) ->
        true

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        Process.sleep(25)
        poll_until(path, deadline)
    end
  end

  defp blank?(path) do
    {_width, _height, _channels, pixels} = Png.decode!(path)
    pixels == :binary.copy(<<0>>, byte_size(pixels))
  end

  defp x_grab!(path) do
    script = Path.expand("qa/lib/xgrab.py", File.cwd!())
    display = System.get_env("DISPLAY")

    if display && File.exists?(script) do
      {out, status} =
        System.cmd("python3", [script, display, path, @window_title], stderr_to_stdout: true)

      if status != 0, do: raise("X grab of #{inspect(@window_title)} failed: #{out}")
    end

    :ok
  end
end
