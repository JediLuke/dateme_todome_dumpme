defmodule TodoMe.TestHelpers.ViewportResizer do
  @moduledoc """
  Sends the reshape event the window driver sends, so the reflow path can be
  exercised without a window manager.

  Ported from quillex's helper of the same name: spex must not hardcode
  coordinates that depend on the window size, because the WM may grant a
  smaller window than asked for.
  """

  def resize(width, height) when is_number(width) and is_number(height) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)
    Scenic.ViewPort.Input.send(viewport, {:viewport, {:reshape, {width, height}}})
  end

  @doc "The viewport's current `{width, height}`."
  def viewport_size do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end
end
