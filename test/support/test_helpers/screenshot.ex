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
  back black, and the write has been seen to race an immediate read. Every
  write it asks for has landed whole before it returns, so `path` holds this
  capture and nothing of an earlier one.
  """
  def take!(path, settle \\ 300) do
    capture!(path, settle)
    {:ok, path}
  end

  @doc """
  As `take!/2`, but returns the PNG's bytes: the very bytes that were checked
  whole, for a caller that decodes them (`Png.decode_binary!/1`) rather than
  read `path` again.
  """
  def capture!(path, settle \\ 300) do
    driver = fn -> ScenicMcp.Tools.take_screenshot(%{"filename" => path}) end

    fresh_shot!(path, driver, settle)
    png = fresh_shot!(path, driver, settle)

    if blank?(png) and x_grab_available?() do
      fresh_shot!(path, fn -> x_grab!(path) end, 0)
    else
      png
    end
  end

  @doc """
  Removes `path`, calls `shoot`, sleeps `settle` ms, then waits for the new
  file to be whole (`await_whole!/3`) and returns its bytes.

  The driver writes the file after the call that asks for it returns, so a
  file already at `path` (an earlier shot, the last run's probe) is whole
  before the new one lands. Removing it first means only a write made after
  this shot was asked for can pass the wait.
  """
  def fresh_shot!(path, shoot, settle, wait_ms \\ 2_000) do
    File.rm(path)
    shoot.()
    Process.sleep(settle)
    await_whole!(path, shoot, wait_ms)
  end

  @doc """
  Waits up to `wait_ms` for `path` to hold a whole PNG, calls `reshoot` once
  if it never does and waits again, then raises with the path and its size.
  Returns the bytes it found whole, read once.

  Under load a read can meet the driver's write empty or cut (spex 340's
  red at a 1-minute load of about 20 decoded `""`). With `fresh_shot!/4`
  removing the file first, nothing here decodes a half-written or a stale
  file.
  """
  def await_whole!(path, reshoot, wait_ms \\ 2_000) do
    with false <- poll_whole(path, wait_ms),
         _shot <- reshoot.(),
         false <- poll_whole(path, wait_ms) do
      raise "screenshot #{path} is not a whole PNG after two waits of #{wait_ms} ms " <>
              "and a second shot (#{size_of(path)})"
    end
  end

  @doc """
  Whether `path` holds a whole PNG: the signature first and the IEND chunk
  last. An empty file, a missing one or one cut short is not.
  """
  def whole_png?(path) do
    case File.read(path) do
      {:ok, data} -> whole_binary?(data)
      _ -> false
    end
  end

  defp whole_binary?(<<0x89, "PNG\r\n", 0x1A, "\n", _::binary>> = data)
       when byte_size(data) >= 20,
       do:
         binary_part(data, byte_size(data) - 12, 12) == <<0::32, "IEND", 0xAE, 0x42, 0x60, 0x82>>

  defp whole_binary?(_data), do: false

  defp size_of(path) do
    case File.stat(path) do
      {:ok, %{size: size}} -> "#{size} bytes"
      {:error, reason} -> inspect(reason)
    end
  end

  defp poll_whole(path, wait_ms),
    do: poll_until(path, System.monotonic_time(:millisecond) + wait_ms)

  # The bytes are read once and judged as read, so a write that lands
  # between a check and a decode cannot slip in.
  defp poll_until(path, deadline) do
    data =
      case File.read(path) do
        {:ok, data} -> data
        _ -> nil
      end

    cond do
      data && whole_binary?(data) ->
        data

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        Process.sleep(25)
        poll_until(path, deadline)
    end
  end

  defp blank?(png) do
    {_width, _height, _channels, pixels} = Png.decode_binary!(png)
    pixels == :binary.copy(<<0>>, byte_size(pixels))
  end

  defp x_grab_available? do
    System.get_env("DISPLAY") != nil and File.exists?(xgrab_script())
  end

  defp xgrab_script, do: Path.expand("qa/lib/xgrab.py", File.cwd!())

  defp x_grab!(path) do
    {out, status} =
      System.cmd("python3", [xgrab_script(), System.get_env("DISPLAY"), path, @window_title],
        stderr_to_stdout: true
      )

    if status != 0, do: raise("X grab of #{inspect(@window_title)} failed: #{out}")
    :ok
  end
end
