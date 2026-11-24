defmodule TodoMe.GUI.ThemeTest do
  @moduledoc """
  The two modes' colour tokens (T-53 acceptance 1): every token's value in
  night and in day, written here as `design/DESIGN.md` "Tokens" writes it,
  so a value that drifts from the approved table is caught. Then the
  contrast DESIGN.md claims for them: the hues drawn as text reach 4.5:1 on
  every fill they can sit on, the status marks 3:1, in both modes.
  """
  use ExUnit.Case, async: false

  alias TodoMe.GUI.Theme

  # DESIGN.md "Tokens" (with the 2026-11-20 amendments) and the two extra
  # tables under "Today's `Theme` names, mapped": {night, day}.
  @design %{
    chrome: {"#1e2029", "#eceef3"},
    surface: {"#262833", "#f8f9fb"},
    card: {"#30333f", "#ffffff"},
    card_hover: {"#363a47", "#eff1f5"},
    selected: {"#34405a", "#e2eaf6"},
    line: {"#3b3f4c", "#dde0e8"},
    text: {"#e8e9ef", "#1f2129"},
    text_muted: {"#aaadbc", "#5b5f6e"},
    text_faint: {"#8a8e9e", "#7d8191"},
    text_inverse: {"#17181e", "#ffffff"},
    accent: {"#7fb2e5", "#2d69ad"},
    accent_hover: {"#96c0ea", "#285f9c"},
    focus: {"#7fb2e5", "#2d69ad"},
    text_selection: {"#38557c", "#bcd4f0"},
    text_selection_idle: {"#454a5a", "#d4d7df"},
    overdue: {"#f0949d", "#b73d38"},
    st_untriaged: {"#8a8fa3", "#7d8191"},
    st_in_progress: {"#6fa3dc", "#2d69ad"},
    st_blocked: {"#df9a6a", "#9a571f"},
    st_done: {"#7fb98a", "#347447"},
    st_cancelled: {"#6a6e7e", "#a9acb6"}
  }

  setup do
    before = Theme.mode()
    on_exit(fn -> Theme.put_mode(before) end)
    :ok
  end

  describe "token/2" do
    test "every colour token has DESIGN.md's value in both modes" do
      for {name, {night, day}} <- @design do
        assert Theme.token(name, :night) == hex(night), "#{name} at night"
        assert Theme.token(name, :day) == hex(day), "#{name} by day"
      end
    end

    test "Theme has exactly DESIGN.md's colour tokens, plus the scrim" do
      assert Theme.tokens() == Enum.sort([:scrim | Map.keys(@design)])
    end

    test "the scrim is a translucent value in each mode" do
      assert Theme.token(:scrim, :night) == {0, 0, 0, 160}
      assert Theme.token(:scrim, :day) == {31, 33, 41, 90}
    end

    test "an unknown token or mode raises rather than drawing a guess" do
      assert_raise KeyError, fn -> Theme.token(:bar, :night) end
      assert_raise FunctionClauseError, fn -> apply(Theme, :token, [:text, :dusk]) end
    end
  end

  describe "the mode" do
    test "is night by default, and token/1 follows put_mode/1" do
      :persistent_term.erase({Theme, :mode})
      assert Theme.mode() == :night
      assert Theme.token(:surface) == hex("#262833")

      Theme.put_mode(:day)
      assert Theme.mode() == :day
      assert Theme.token(:surface) == hex("#f8f9fb")

      Theme.put_mode(:night)
      assert Theme.token(:surface) == hex("#262833")
    end

    test "only night and day are modes" do
      assert Theme.modes() == [:night, :day]
      assert_raise FunctionClauseError, fn -> apply(Theme, :put_mode, [:dusk]) end
    end
  end

  describe "date_picker_colors/0" do
    test "names every DatePicker colour, from the tokens of the mode in force" do
      for mode <- [:night, :day] do
        Theme.put_mode(mode)
        colors = Theme.date_picker_colors()

        assert Map.keys(colors) |> Enum.sort() ==
                 ScenicWidgets.DatePicker.default_colors() |> Map.keys() |> Enum.sort()

        assert colors.dropdown_bg == Theme.token(:card, mode)
        assert colors.border == Theme.token(:line, mode)
        assert colors.text == Theme.token(:text, mode)
        assert colors.day_name_text == Theme.token(:text_faint, mode)
        assert colors.day_selected == Theme.token(:accent, mode)
        assert colors.day_selected_text == Theme.token(:text_inverse, mode)
        assert colors.day_today_ring == Theme.token(:accent, mode)
      end
    end

    test "by day no colour of the picker is one of its dark defaults" do
      Theme.put_mode(:day)
      dark = ScenicWidgets.DatePicker.default_colors() |> Map.values() |> MapSet.new()

      for {key, colour} <- Theme.date_picker_colors() do
        refute colour in dark, "#{key} by day is the night default #{inspect(colour)}"
      end
    end
  end

  describe "contrast, as DESIGN.md measures it" do
    @fills [:chrome, :surface, :card, :card_hover, :selected]

    test "text and muted text reach 4.5:1 on the page and on a card" do
      for mode <- Theme.modes(), fg <- [:text, :text_muted], bg <- [:surface, :card] do
        assert ratio(fg, bg, mode) >= 4.5, "#{fg} on #{bg} (#{mode})"
      end
    end

    test "muted text reaches 4.5:1 on the open TODO's fill" do
      # DESIGN.md changelog 2026-11-24: night `text_muted` #aaadbc, 4.64 on
      # `selected` (a row's dates on the open row).
      for mode <- Theme.modes() do
        assert ratio(:text_muted, :selected, mode) >= 4.5, "text_muted on selected (#{mode})"
      end
    end

    test "a hue drawn as text reaches 4.5:1 on every fill it can sit on" do
      for mode <- Theme.modes(),
          fg <- [:overdue, :accent, :st_done, :st_blocked],
          bg <- @fills,
          # 4.42: DESIGN.md says the list never draws the waiting hue as text
          # on the open row's fill.
          {mode, fg, bg} != {:night, :st_blocked, :selected} do
        assert ratio(fg, bg, mode) >= 4.5, "#{fg} on #{bg} (#{mode})"
      end
    end

    test "text on accent and on overdue (a primary and a danger button) reaches 4.5:1" do
      for mode <- Theme.modes(), bg <- [:accent, :overdue] do
        assert ratio(:text_inverse, bg, mode) >= 4.5, "text_inverse on #{bg} (#{mode})"
      end
    end

    test "status marks reach 3:1 on surface, card and selected; cancelled stays under on purpose" do
      for mode <- Theme.modes(), bg <- [:surface, :card, :selected] do
        for st <- [:st_untriaged, :st_in_progress, :st_blocked, :st_done] do
          assert ratio(st, bg, mode) >= 3.0, "#{st} on #{bg} (#{mode})"
        end

        assert ratio(:st_cancelled, bg, mode) < 3.0, "st_cancelled on #{bg} (#{mode})"
      end
    end
  end

  defp hex("#" <> <<r::binary-size(2), g::binary-size(2), b::binary-size(2)>>) do
    {String.to_integer(r, 16), String.to_integer(g, 16), String.to_integer(b, 16)}
  end

  defp ratio(fg, bg, mode) do
    [a, b] = Enum.map([fg, bg], &luminance(Theme.token(&1, mode)))
    (max(a, b) + 0.05) / (min(a, b) + 0.05)
  end

  defp luminance({r, g, b}) do
    [r, g, b]
    |> Enum.map(fn c ->
      s = c / 255
      if s <= 0.03928, do: s / 12.92, else: :math.pow((s + 0.055) / 1.055, 2.4)
    end)
    |> then(fn [r, g, b] -> 0.2126 * r + 0.7152 * g + 0.0722 * b end)
  end
end
