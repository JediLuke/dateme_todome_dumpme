defmodule TodoMe.GUI.QuestionRingAndLineTest do
  @moduledoc """
  The question panels' ring keys and their line (Merlinex M-434, QA F-347).

  `Button.ring_move/4`: Tab and Right go on, Shift+Tab and Left go back,
  wrapping, as on Merlinex's river prompts; Alt/Ctrl with an arrow is a
  chord, not a ring move. ConfirmQuit, ConfirmDelete and ConfirmComplete
  move their rings with it.

  `ConfirmQuit.fit_line/2`: a long TODO title is cut inside its quotes, so
  ` isn't saved.` stays whole.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.ConfirmQuit
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.Button

  @two [:keep, :discard]
  @three [:no, :one, :all]

  test "Right and Left move a two-button ring, as Tab and Shift+Tab do" do
    assert Button.ring_move(@two, :keep, :key_right, []) == :discard
    assert Button.ring_move(@two, :discard, :key_left, []) == :keep
    assert Button.ring_move(@two, :keep, :key_tab, []) == :discard
    assert Button.ring_move(@two, :discard, :key_tab, [:shift]) == :keep
  end

  test "the ring wraps both ways over three buttons" do
    assert Button.ring_move(@three, :all, :key_right, []) == :no
    assert Button.ring_move(@three, :no, :key_left, []) == :all
    assert Button.ring_move(@three, :one, :key_left, []) == :no
    assert Button.ring_move(@three, :one, :key_tab, [:shift]) == :no
  end

  test "an arrow with Alt or Ctrl is a chord, and other keys are no ring move" do
    assert Button.ring_move(@two, :keep, :key_right, [:alt]) == nil
    assert Button.ring_move(@two, :keep, :key_left, [:ctrl]) == nil
    assert Button.ring_move(@two, :keep, :key_up, []) == nil
  end

  defp width(text) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  test "a long title is cut inside its quotes and the sentence's end stays whole" do
    title = String.duplicate("Paint the shed green ", 3) |> String.trim()
    assert String.length(title) > 60
    line = ConfirmQuit.fit_line({:quoted, ~s(Your edit to "), title, ~s(" isn't saved.)}, 472)

    assert String.starts_with?(line, ~s(Your edit to "Paint the shed))
    assert String.ends_with?(line, ~s(…" isn't saved.))
    assert width(line) <= 472
  end

  test "a title that fits is drawn whole" do
    line = ConfirmQuit.fit_line({:quoted, ~s(Your edit to "), "Shed", ~s(" isn't saved.)}, 472)
    assert line == ~s(Your edit to "Shed" isn't saved.)
  end

  test "a plain line is unchanged when it fits" do
    assert ConfirmQuit.fit_line("Your draft in New TODO isn't saved.", 472) ==
             "Your draft in New TODO isn't saved."
  end
end
