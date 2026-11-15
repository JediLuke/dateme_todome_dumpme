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

    if blank?(path), do: x_grab!(path)
    {:ok, path}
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
