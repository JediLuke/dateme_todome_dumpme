defmodule TodoMe.GUI.Theme do
  @moduledoc "TodoMe's shared Scenic colors and fills."

  def background(height), do: {:linear, {0, 0, 0, height, :blue, :dark_slate_blue}}
  def text, do: :white
  def panel, do: :light_slate_gray
  def column, do: :slate_gray
  def column_header, do: :dark_slate_blue
  def tile, do: :white
  def tile_text, do: :black
  def tag_fill, do: :light_blue
  def tag_text, do: :black
  def selected, do: :yellow
end
