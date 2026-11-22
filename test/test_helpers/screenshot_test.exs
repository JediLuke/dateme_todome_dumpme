defmodule TodoMe.TestHelpers.ScreenshotTest do
  @moduledoc """
  T-132: a screenshot is decoded only once the file is a whole PNG. Under
  load the driver's write was met half-way and spex 340 decoded `""`.
  """
  use ExUnit.Case, async: true

  alias TodoMe.TestHelpers.Screenshot

  # The smallest whole PNG: 1×1 truecolor, one black pixel.
  @whole <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR", 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0,
           0, 0x90, 0x77, 0x53, 0xDE, 0, 0, 0, 12, "IDAT", 0x08, 0xD7, 0x63, 0x60, 0x60, 0x60, 0,
           0, 0, 4, 0, 1, 0x27, 0x34, 0x27, 0x0A, 0, 0, 0, 0, "IEND", 0xAE, 0x42, 0x60, 0x82>>

  setup do
    dir = Path.join(System.tmp_dir!(), "screenshot_test_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {:ok, path: Path.join(dir, "shot.png")}
  end

  test "a whole PNG is whole and decodes", %{path: path} do
    File.write!(path, @whole)
    assert Screenshot.whole_png?(path)
    assert {1, 1, 3, <<0, 0, 0>>} = TodoMe.TestHelpers.Png.decode!(path)
  end

  test "an empty file, a cut one and a missing one are not whole", %{path: path} do
    refute Screenshot.whole_png?(path)

    File.write!(path, "")
    refute Screenshot.whole_png?(path)

    File.write!(path, binary_part(@whole, 0, byte_size(@whole) - 5))
    refute Screenshot.whole_png?(path)
  end

  test "await_whole! waits for a write that lands late, without reshooting", %{path: path} do
    File.write!(path, "")
    spawn(fn -> Process.sleep(100) && File.write!(path, @whole) end)

    assert :ok = Screenshot.await_whole!(path, fn -> flunk("reshot") end, 1_000)
  end

  test "await_whole! shoots again when the file never becomes whole", %{path: path} do
    File.write!(path, binary_part(@whole, 0, 20))
    assert :ok = Screenshot.await_whole!(path, fn -> File.write!(path, @whole) end, 100)
  end

  test "await_whole! raises with the path and the size when a reshoot does not help",
       %{path: path} do
    File.write!(path, "")

    error =
      assert_raise RuntimeError, fn ->
        Screenshot.await_whole!(path, fn -> File.write!(path, "half") end, 50)
      end

    assert error.message =~ path
    assert error.message =~ "4 bytes"
  end
end
