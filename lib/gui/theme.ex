defmodule TodoMe.GUI.Theme do
  @moduledoc """
  TodoMe's visual tokens.

  Every colour, font and spacing decision in the GUI comes from here, so the
  aesthetic pass is a set of edits to this module rather than surgery on eight
  components. Components take a token, never a literal.

  ## Where the palette comes from

  TodoMe and quillex are meant to sit side by side and will eventually share a
  window system, so the palette is quillex's rather than a second scheme that
  merely coexists with it:

  * chrome `#232530` — quillex's side-nav background (`Quillex.Utils.SideNavThemes`)
  * bars `#2d2d2d`, surfaces `#303342` — its bar and selection greys
  * accent `#64a0dc` (active bar / focus ring) and `#0096ff` (the tab bar's
    selection indicator, `ScenicWidgets.TabBar` defaults)
  * cursor row `#3c5078` — its active-row blue
  * content cards `:medium_slate_blue`, the editor slate from
    `Quillex.GUI.Theme.editor_colors/0`

  Semantic hues (status, priority, overdue) are desaturated to sit on that
  palette. Pure `:red`/`:orange`/`:green` on a dark slate reads as an alarm,
  and in a TODO list almost everything would be shouting.

  ## Font

  One font, IBM Plex Mono, with its metrics passed explicitly to every widget
  that needs to measure text — quillex learned that the hard way (widgets that
  default to `:roboto_mono` render at the wrong width against a different
  face).
  """

  # ── font ──────────────────────────────────────────────────────────────────

  @doc "The font map (name, size, metrics) for a given size."
  def font(size) when is_integer(size) and size > 0 do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    %{name: :ibm_plex_mono, size: size, metrics: metrics}
  end

  @doc "Named type sizes, so components do not invent their own scale."
  def font_size(:title), do: 30
  def font_size(:heading), do: 20
  def font_size(:body), do: 16
  def font_size(:label), do: 14
  def font_size(:small), do: 12

  def font_name, do: :ibm_plex_mono

  # ── spacing ───────────────────────────────────────────────────────────────

  @doc "A 4px-based spacing scale; every gap and inset comes from here."
  def space(:xs), do: 4
  def space(:sm), do: 8
  def space(:md), do: 12
  def space(:lg), do: 20
  def space(:xl), do: 32
  # Between the status bar's items (DESIGN.md "Status bar", T-98).
  def space(:status_gap), do: 16

  @doc "Fixed chrome heights, in unscaled pixels."
  def height(:tools_bar), do: 52
  def height(:status_bar), do: 26
  def height(:row), do: 56
  def height(:card), do: 64
  def height(:column_header), do: 30
  def height(:control), do: 32
  # The status bar error's × (shell spec §2: "a 20 × 20 × that dismisses it").
  def height(:dismiss), do: 20

  @doc "Corner radius for cards, tiles and panels."
  def radius, do: 4

  # ── surfaces ──────────────────────────────────────────────────────────────

  @doc """
  A colour token.

  Surfaces stack from back to front: `:chrome` (the window), `:bar` (tools and
  status), `:surface` (panes and columns), `:surface_raised` (column headers,
  chips), `:card`. Then `:cursor` for the keyboard row, `:selected` for the
  open TODO's outline, `:accent` for focus. Text is `:text`, `:text_muted`,
  `:text_inverse`, and `:link` for a description's links; `:border` separates. Semantics: `:overdue`, `:warning`,
  `:success`, `:error`. `:panel` and `:scrim` belong to modals, `:slate` is
  quillex's editor blue for content emphasis.
  """
  # The window background, behind every layer.
  def color(:chrome), do: {35, 37, 47}

  # Tools and status bars — one step up from the chrome.
  def color(:bar), do: {45, 45, 50}

  # Panes and Kanban columns.
  def color(:surface), do: {48, 51, 62}

  # A Kanban column header.
  def color(:surface_raised), do: {55, 58, 70}

  # Dialog panels (matches ScenicWidgets.ModalShell's own panel).
  def color(:panel), do: {45, 48, 55}

  # The dim behind a modal.
  def color(:scrim), do: {0, 0, 0, 160}

  # A TODO card at rest.
  def color(:card), do: {72, 74, 96}

  # The card under the mouse.
  def color(:card_hover), do: {84, 87, 112}

  # The keyboard cursor row.
  def color(:cursor), do: {60, 80, 120}

  # The open (details) TODO's outline.
  def color(:selected), do: {0, 150, 255}

  # The focus ring / active bar accent.
  def color(:accent), do: {100, 160, 220}

  # Content emphasis — quillex's editor slate.
  def color(:slate), do: :medium_slate_blue

  # ── text ──────────────────────────────────────────────────────────────────

  def color(:text), do: {235, 236, 242}
  def color(:text_muted), do: {150, 152, 165}
  # A disabled menu row's label and key (DESIGN.md `text_faint`, Night
  # `#8a8e9e`; T-97). T-53 brings the rest of that palette.
  def color(:text_faint), do: {138, 142, 158}
  def color(:text_inverse), do: {24, 25, 32}
  def color(:border), do: {66, 69, 84}

  # A link in a description (QA B-075): brighter than the accent, so it
  # reads as clickable text rather than as focus.
  def color(:link), do: {120, 180, 255}

  # ── semantics ─────────────────────────────────────────────────────────────

  # Overdue: warm, but not an alarm.
  def color(:overdue), do: {214, 106, 106}
  def color(:warning), do: {214, 166, 106}
  def color(:success), do: {122, 178, 130}
  def color(:error), do: {224, 118, 118}

  @doc """
  Status colours, `nil` being untriaged.

  Done and cancelled recede rather than advance: a finished TODO should not be
  the brightest thing on the board.
  """
  def status_color(nil), do: {120, 124, 145}
  def status_color("in_progress"), do: {100, 160, 220}
  def status_color("blocked"), do: {214, 140, 106}
  def status_color("done"), do: {122, 178, 130}
  def status_color("cancelled"), do: {96, 99, 115}
  def status_color(_unknown), do: {120, 124, 145}

  @doc """
  Priority colours across the Fibonacci ladder.

  Three bands rather than a continuous ramp: the eye cannot rank ten shades,
  and the number is on the badge for anyone who needs the exact value.
  """
  def priority_color(nil), do: {110, 113, 132}
  def priority_color(priority) when is_integer(priority) and priority <= 2, do: {214, 106, 106}
  def priority_color(priority) when is_integer(priority) and priority <= 8, do: {214, 166, 106}
  def priority_color(priority) when is_integer(priority), do: {120, 150, 190}

  @doc "Foreground for text drawn on a status or priority chip."
  def chip_text_color, do: {24, 25, 32}

  # ── the two modes (T-53; design/DESIGN.md "Tokens") ──────────────────────
  #
  # The approved direction's colours, each with a night and a day value.
  # T-53 lands in parts: this table and the mode come first, and nothing
  # draws from them yet; `color/1` above keeps today's palette until the next
  # part maps today's names onto these (DESIGN.md "Today's `Theme` names,
  # mapped"). A component will never branch on the mode: it asks for a token.

  @modes [:night, :day]

  # {night, day}, as DESIGN.md's table gives them.
  @tokens %{
    # toolbar, status bar, the views rail
    chrome: {{30, 32, 41}, {236, 238, 243}},
    # the page; list rows sit on it
    surface: {{38, 40, 51}, {248, 249, 251}},
    # details card, board cards, calendar cells, the segmented control's "on"
    card: {{48, 51, 63}, {255, 255, 255}},
    # hover on a row, card or cell
    card_hover: {{54, 58, 71}, {239, 241, 245}},
    # the open row, the selected day's fill
    selected: {{52, 64, 90}, {226, 234, 246}},
    # hairlines between rows, card outlines, the tab underline's track
    line: {{59, 63, 76}, {221, 224, 232}},
    # titles, values
    text: {{232, 233, 239}, {31, 33, 41}},
    # dates, labels, inactive tabs
    text_muted: {{163, 166, 181}, {91, 95, 110}},
    # counts, closed titles, "+ add" affordances
    text_faint: {{138, 142, 158}, {125, 129, 145}},
    # text on accent, and on overdue (a danger button)
    text_inverse: {{23, 24, 30}, {255, 255, 255}},
    # primary button, focus, today's day number, the active tab's underline
    accent: {{127, 178, 229}, {45, 105, 173}},
    # the primary button under the pointer or pressed
    accent_hover: {{150, 192, 234}, {40, 95, 156}},
    # selected text in the field that has focus
    text_selection: {{56, 85, 124}, {188, 212, 240}},
    # selected text in a field that does not have focus
    text_selection_idle: {{69, 74, 90}, {212, 215, 223}},
    # late, and only late
    overdue: {{240, 148, 157}, {183, 61, 56}},
    # the dim behind a modal
    scrim: {{0, 0, 0, 160}, {31, 33, 41, 90}},
    # the five status hues: marks, held to 3:1 (cancelled below it on purpose)
    st_untriaged: {{138, 143, 163}, {125, 129, 145}},
    st_in_progress: {{111, 163, 220}, {45, 105, 173}},
    st_blocked: {{223, 154, 106}, {154, 87, 31}},
    st_done: {{127, 185, 138}, {52, 116, 71}},
    st_cancelled: {{106, 110, 126}, {169, 172, 182}}
  }

  @mode_key {__MODULE__, :mode}

  @doc "The two modes, night first (the default)."
  def modes, do: @modes

  @doc "Every token name `token/2` knows."
  def tokens, do: [:focus | Map.keys(@tokens)] |> Enum.sort()

  @doc "The mode the app draws in: `:night` until `put_mode/1` says otherwise."
  def mode, do: :persistent_term.get(@mode_key, :night)

  @doc "Sets the mode. Callers redraw; this module only answers."
  def put_mode(mode) when mode in @modes, do: :persistent_term.put(@mode_key, mode)

  @doc "A DESIGN.md token's value in the current mode."
  def token(name), do: token(name, mode())

  @doc "A DESIGN.md token's value in the given mode."
  # The focus ring is the accent in both modes (DESIGN.md: `focus` = `accent`).
  def token(:focus, mode), do: token(:accent, mode)
  def token(name, :night), do: @tokens |> Map.fetch!(name) |> elem(0)
  def token(name, :day), do: @tokens |> Map.fetch!(name) |> elem(1)

  # ── widget themes ─────────────────────────────────────────────────────────

  @doc """
  A Scenic widget theme built from our tokens.

  Scenic validates these maps and requires every one of `:text`,
  `:background`, `:border`, `:active`, `:thumb` and `:focus` — a missing key
  raises at render time, not at compile time, so the maps are built here once
  rather than by hand in each component.
  """
  def widget_theme(variant \\ :default)

  def widget_theme(:default) do
    %{
      text: color(:text),
      background: color(:surface_raised),
      border: color(:border),
      active: color(:cursor),
      thumb: color(:accent),
      focus: color(:accent)
    }
  end

  def widget_theme(:primary) do
    %{widget_theme(:default) | background: color(:cursor), border: color(:accent)}
  end

  def widget_theme(:danger) do
    %{widget_theme(:default) | background: color(:overdue), border: color(:error)}
  end

  @doc "Colours for `ScenicWidgets.TextField`."
  def field_colors do
    %{
      text: color(:text),
      background: color(:surface),
      cursor: color(:accent),
      line_numbers: color(:text_muted),
      border: color(:border),
      focused_border: color(:accent)
    }
  end

  @doc "Field colours for a field sitting on a raised panel."
  def field_colors(:sunken) do
    %{field_colors() | background: color(:chrome)}
  end

  # ── which text goes on which surface ─────────────────────────────────────

  @doc """
  The text tokens and the surfaces each is drawn on, as `{text, surface}`.

  This is a declaration, for `test/architecture/design_discipline_test.exs`
  to hold every pair at WCAG's 4.5:1. A component that puts a text token on
  a surface not listed here should add the pair. A token is a `color/1` name,
  `{:status, status}`, `{:priority, priority}` or `:chip_text`.
  """
  def text_pairs do
    # Body text and muted text go on every surface. A card is filled with
    # `:cursor` or `:card_hover` instead of `:card` when it is the cursor's
    # or the pointer's (`TodoCard.surface_fill/2`), and keeps all its text.
    for(
      fg <- [:text, :text_muted],
      bg <- [:chrome, :bar, :surface, :surface_raised, :panel, :card, :card_hover, :cursor],
      do: {fg, bg}
    ) ++
      [
        # A description's links, in the details pane.
        {:link, :surface},
        # A due date: on a list row or card in any of its fills, and in the
        # details pane.
        {:overdue, :card},
        {:overdue, :card_hover},
        {:overdue, :cursor},
        {:overdue, :surface},
        # A date due today, in accent, on a list row or card in any of its
        # fills (`TodoCard`'s date cue).
        {:accent, :card},
        {:accent, :card_hover},
        {:accent, :cursor},
        # Accent text: the details pane's "Editing" and its pick note, the
        # calendar's pager links, New TODO's parent-pick note.
        {:accent, :surface},
        {:accent, :panel},
        # New TODO's similar-titles list: a done or cancelled match's word.
        {:success, :panel},
        {:warning, :panel},
        # The status bar's messages (info in accent); New TODO's error line.
        {:accent, :bar},
        {:warning, :bar},
        {:error, :bar},
        # "n late" and a write error ("! …") on the status bar.
        {:overdue, :bar},
        {:error, :panel},
        # A card's "n/m" subtasks count when all are done, in any fill.
        {:success, :card},
        {:success, :card_hover},
        {:success, :cursor},
        # A primary and a danger button's label.
        {:text_inverse, :accent},
        {:text_inverse, :error}
      ] ++
      for(p <- [nil, 1, 5, 13], do: {:chip_text, {:priority, p}})
  end

  @doc """
  Marks (a dot, a stripe, a column bar) are held to 3:1 rather than text's
  4.5, on the surfaces they are drawn on. The status hues: a card's stripe in
  its three fills, the board's column bar on its header (`:surface_raised`).
  A card's left bar takes two more hues (`TodoCard.accent_color/2`): the
  cursor's accent on the cursor fill, and overdue on the card's other two.
  """
  def mark_pairs do
    for(
      s <- [nil, "in_progress", "blocked", "done", "cancelled"],
      bg <- [:surface, :surface_raised, :card, :card_hover, :cursor],
      do: {{:status, s}, bg}
    ) ++
      [
        {:accent, :cursor},
        {:overdue, :card},
        {:overdue, :card_hover},
        # The status bar error's × (shell spec §2).
        {:text_faint, :bar}
      ]
  end

  @doc "The colour behind a token named in `text_pairs/0` or `mark_pairs/0`."
  def pair_color({:status, status}), do: status_color(status)
  def pair_color({:priority, priority}), do: priority_color(priority)
  def pair_color(:chip_text), do: chip_text_color()
  def pair_color(name) when is_atom(name), do: color(name)
end
