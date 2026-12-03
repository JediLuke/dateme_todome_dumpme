defmodule TodoMe.GUI.Widgets.TodoCardTest do
  @moduledoc """
  The card's geometry on a list row, where several right-aligned things share
  two lines: the priority badge and the `n/m` pill beside the title, the
  `↳ parent` badge and the date label under it.

  From QA B-082: a parent's long title ran under its pill, and on a child
  with a due date the badge and "due …" were drawn over each other.
  """
  use ExUnit.Case, async: true

  alias Scenic.Graph
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.TodoCard

  @width 840
  @long "Write TodoMe spex and then a very long tail so the title is much wider than the row"

  defp draw(tidbit_attrs, opts) do
    tidbit =
      struct(Memelex.TidBit, Map.merge(%{uuid: "u1", title: "child", tags: []}, tidbit_attrs))

    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {@width, Theme.height(:row)}})

    Graph.build()
    |> TodoCard.draw(Map.merge(%{tidbit: tidbit, variant: :row, frame: frame}, opts))
  end

  # Every text primitive as `{text, left, right}`, measured as drawn.
  defp texts(graph) do
    size = Theme.font_size(:small)

    for {_uid, %{module: Scenic.Primitive.Text} = p} <- graph.primitives do
      {x, _y} = Map.get(p.transforms, :translate, {0, 0})
      font_size = Map.get(p.styles, :font_size, size)
      %{metrics: metrics} = Theme.font(font_size)
      width = FontMetrics.width(p.data, font_size, metrics)

      case Map.get(p.styles, :text_align) do
        :right -> {p.data, x - width, x}
        :center -> {p.data, x - width / 2, x + width / 2}
        _left -> {p.data, x, x + width}
      end
    end
  end

  defp text_starting(graph, prefix) do
    Enum.find(texts(graph), fn {text, _l, _r} -> String.starts_with?(text, prefix) end) ||
      flunk(
        "no text starting #{inspect(prefix)} in #{inspect(Enum.map(texts(graph), &elem(&1, 0)))}"
      )
  end

  test "a parent badge ends left of the child's date label" do
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()
    graph = draw(%{meta: [%{"due_date" => due}]}, %{parent_title: "Write TodoMe spex"})

    {_badge, _badge_left, badge_right} = text_starting(graph, "↳")
    {_date, date_left, _date_right} = text_starting(graph, "due ")

    assert badge_right < date_left,
           "the ↳ badge (to #{badge_right}) runs into \"due …\" (from #{date_left})"
  end

  test "a long parent is ellipsised, not cut mid-word" do
    graph = draw(%{}, %{parent_title: @long})
    {badge, _l, _r} = text_starting(graph, "↳")

    assert String.ends_with?(badge, "…"), "badge reads #{inspect(badge)}"
  end

  test "a parent's long title stops short of its n/m pill" do
    graph = draw(%{title: @long}, %{subtask_progress: {0, 1}})
    {_title, _left, title_right} = text_starting(graph, "Write")
    {_pill, pill_left, _pill_right} = text_starting(graph, "0/1")

    # The pill's text is centred in a 46px badge, about 12px in from its edge.
    assert title_right < pill_left - 12,
           "the title (to #{title_right}) runs under the 0/1 pill (from #{pill_left})"
  end

  # A board card beside the open details pane: five columns share ≈840 px.
  @card_width 158

  defp draw_card(tidbit_attrs, opts, width \\ @card_width) do
    tidbit =
      struct(Memelex.TidBit, Map.merge(%{uuid: "u1", title: "child", tags: []}, tidbit_attrs))

    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, Theme.height(:card)}})

    Graph.build()
    |> TodoCard.draw(Map.merge(%{tidbit: tidbit, variant: :card, frame: frame}, opts))
  end

  # Every text primitive as `{text, left, right, baseline}`.
  defp placed_texts(graph) do
    for {_uid, %{module: Scenic.Primitive.Text} = p} <- graph.primitives,
        {text, left, right} = measure(p) do
      {_x, y} = Map.get(p.transforms, :translate, {0, 0})
      {text, left, right, y}
    end
  end

  defp measure(p) do
    {x, _y} = Map.get(p.transforms, :translate, {0, 0})
    font_size = Map.get(p.styles, :font_size, Theme.font_size(:small))
    %{metrics: metrics} = Theme.font(font_size)
    width = FontMetrics.width(p.data, font_size, metrics)

    case Map.get(p.styles, :text_align) do
      :right -> {p.data, x - width, x}
      :center -> {p.data, x - width / 2, x + width / 2}
      _left -> {p.data, x, x + width}
    end
  end

  # No two texts on the same line share a pixel, and none leaves the card.
  defp assert_no_overlap(graph, width \\ @card_width) do
    texts = placed_texts(graph)

    for {text, left, right, _y} <- texts do
      assert left >= 0 and right <= width,
             "#{inspect(text)} (#{round(left)}..#{round(right)}) leaves the #{width} px card"
    end

    for {a, al, ar, ay} <- texts, {b, bl, br, by} <- texts, a < b, abs(ay - by) < 8 do
      assert ar <= bl or br <= al,
             "#{inspect(a)} (#{round(al)}..#{round(ar)}) and #{inspect(b)} " <>
               "(#{round(bl)}..#{round(br)}) are drawn over each other"
    end
  end

  # QA B-087: the title got ≈1 px between a reserved priority slot and the pill.
  test "a narrow board card with subtasks and no priority keeps its title" do
    graph = draw_card(%{title: "Old idea"}, %{subtask_progress: {1, 1}})

    {title, _l, _r} = text_starting(graph, "Old")
    assert String.length(String.trim_trailing(title, "…")) >= 4, "title reads #{inspect(title)}"
    assert_no_overlap(graph)
  end

  test "a narrow board card with a priority and subtasks keeps a readable title" do
    graph =
      draw_card(%{title: "Write TodoMe spex", meta: [%{"priority" => 3}]}, %{
        subtask_progress: {0, 2}
      })

    {title, _l, _r} = text_starting(graph, "Wri")
    assert String.length(String.trim_trailing(title, "…")) >= 4, "title reads #{inspect(title)}"
    assert text_starting(graph, "0/2")
    assert_no_overlap(graph)
  end

  # Merlinex F-093: "Buy flour" read "Buy…" beside "P1" with ≈40 px to
  # spare: the card gave the two-letter mark a row's whole 46 px slot.
  test "a narrow board card gives its priority mark only the room it takes" do
    graph = draw_card(%{title: "Buy flour", meta: [%{"priority" => 1}]}, %{})

    assert text_starting(graph, "Buy flour")
    {_p, _l, p_right, _y} = Enum.find(placed_texts(graph), &(elem(&1, 0) == "P1"))
    assert p_right <= @card_width - 8
    assert_no_overlap(graph)
  end

  # QA B-128: "Done" and "due 2026-10-20" read "Bone2026-10-20".
  test "a narrow board card's status and date are not drawn over each other" do
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()

    for status <- ["done", "blocked", "in_progress", "cancelled"] do
      graph =
        draw_card(
          %{title: "Pay the electricity bill", status: status, meta: [%{"due_date" => due}]},
          %{}
        )

      assert text_starting(graph, "due ")
      assert_no_overlap(graph)
    end
  end

  # QA B-233: at 1000×700 with the pane open a card is ≈90 px wide; titles ran
  # under the priority badge and off the card, as did "Blocked" and the date.
  @tiny_card 90

  test "a 90 px card keeps every text inside it and apart" do
    overdue = Date.add(Date.utc_today(), -3) |> Date.to_iso8601()
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()

    cards = [
      {%{title: "Write TodoMe spex", meta: [%{"priority" => 3}]}, %{}},
      {%{title: "Write TodoMe spex", meta: [%{"priority" => 1}]}, %{subtask_progress: {0, 2}}},
      {%{title: "Old idea"}, %{subtask_progress: {1, 1}}},
      {%{title: "Pay the bill", status: "cancelled", meta: [%{"due_date" => overdue}]}, %{}},
      {%{title: "Pay the bill", status: "blocked", meta: [%{"due_date" => overdue}]}, %{}},
      {%{title: "Pay", status: "blocked", meta: [%{"priority" => 2, "due_date" => due}]}, %{}}
    ]

    for {attrs, opts} <- cards do
      graph = draw_card(attrs, opts, @tiny_card)
      assert_no_overlap(graph, @tiny_card)
      {title, _l, _r} = text_starting(graph, String.slice(attrs.title, 0, 1))
      assert String.length(String.trim_trailing(title, "…")) >= 2, "title reads #{inspect(title)}"
    end
  end

  test "a 90 px card shows its priority on the second line" do
    graph = draw_card(%{title: "Write TodoMe spex", meta: [%{"priority" => 3}]}, %{}, @tiny_card)

    {_title, _l, title_right} = text_starting(graph, "Wri")
    {_p, p_left, _r, p_y} = Enum.find(placed_texts(graph), &(elem(&1, 0) == "P3"))

    assert p_y > 30, "P3 is still on the title line (baseline #{p_y})"
    assert title_right <= @tiny_card - 8
    assert p_left >= 34
  end

  test "a wide board card still shows its status beside the date" do
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()

    tidbit =
      struct(Memelex.TidBit, %{
        uuid: "u1",
        title: "Pay",
        tags: [],
        status: "done",
        meta: [%{"due_date" => due}]
      })

    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {330, Theme.height(:card)}})
    graph = TodoCard.draw(Graph.build(), %{tidbit: tidbit, variant: :card, frame: frame})

    assert text_starting(graph, "Done")
    assert text_starting(graph, "due ")
  end

  # QA B-241: a title cut at a space read "Pay …", a gap before the "…".
  test "a title cut at a space has no gap before its …" do
    title = "Pay the electricity bill before Friday morning"

    for width <- 80..400//2 do
      graph = draw_card(%{title: title}, %{}, width)
      {shown, _l, _r} = text_starting(graph, "P")

      refute shown =~ ~r/\s…$/u, "a #{width} px card reads #{inspect(shown)}"
    end
  end

  # QA B-215: a label wider than the row's chip space was not drawn at all.
  test "a label too long for the chip space is cut with …, not dropped" do
    label = "a-label-long-enough-to-run-past-the-search-popups-right-edge"
    graph = draw(%{tags: ["#TODO", label]}, %{})
    {chip, chip_left, chip_right} = text_starting(graph, "a-label")

    assert String.ends_with?(chip, "…"), "chip reads #{inspect(chip)}"

    assert chip_right - chip_left <= @width * 0.4,
           "the chip's text (#{round(chip_right - chip_left)} px) is wider than the row's 40%"
  end

  # QA B-377: a later label that didn't fit was dropped with no sign.
  test "a later label that doesn't fit is cut, and labels past the room are counted" do
    long = "a-very-long-label-that-keeps-going-and-going-and-going"
    graph = draw(%{tags: ["#TODO", "2026-10-15", long]}, %{})
    {chip, _l, chip_right} = text_starting(graph, "a-very")

    assert String.ends_with?(chip, "…"), "chip reads #{inspect(chip)}"
    assert chip_right <= @width, "the cut chip runs off the row"

    many = for n <- 1..12, do: "label-number-#{n}"
    graph = draw(%{tags: ["#TODO" | many]}, %{})
    texts = Enum.map(texts(graph), &elem(&1, 0))
    shown = Enum.count(texts, &String.starts_with?(&1, "label-number-"))
    {more, _l, more_right} = text_starting(graph, "+")

    assert shown + String.to_integer(String.trim_leading(more, "+")) == 12,
           "#{shown} drawn and #{inspect(more)} don't add up to 12: #{inspect(texts)}"

    assert more_right <= @width, "the +N chip runs off the row"

    # A first label cut to the space leaves room to count the rest.
    first = "a-label-long-enough-to-run-past-the-search-popups-right-edge"
    graph = draw(%{tags: ["#TODO", first, "kitchen", "plumbing"]}, %{})
    {chip, _l, chip_right} = text_starting(graph, "a-label")
    {more, more_left, _r} = text_starting(graph, "+")

    assert String.ends_with?(chip, "…")
    assert more == "+2"
    assert chip_right < more_left, "the cut chip runs into +2"
  end

  # QA B-287: a row's chips took 40% of its width from wherever they started,
  # so on a half-width list, or past a deep row's indent and "waiting on N",
  # they ran over its date label.
  test "a row's tag chips stop short of its date label" do
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()
    tags = ["logistics", "expedition-planning", "supplies", "maps", "x"]

    tidbit = %{
      tags: tags,
      status: "in_progress",
      meta: [%{"due_date" => due, "priority" => 2}]
    }

    for width <- [420, 500, 640, 840], depth <- [0, 3], waiting <- [nil, 2] do
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, Theme.height(:row)}})

      graph =
        Graph.build()
        |> TodoCard.draw(%{
          tidbit: struct(Memelex.TidBit, Map.merge(%{uuid: "u1", title: "child"}, tidbit)),
          variant: :row,
          frame: frame,
          depth: depth,
          waiting: waiting
        })

      try do
        assert_no_overlap(graph, width)
      rescue
        e in ExUnit.AssertionError ->
          flunk("#{width} px row, depth #{depth}, waiting #{inspect(waiting)}: #{e.message}")
      end
    end
  end

  # QA B-288: with the chips leaving a few px, the `↳ parent` badge or a note
  # was cut to "↳…" or "d…" and drawn right-aligned back over the last chip.
  test "a squeezed parent badge or row note is left out, never drawn over a chip" do
    due = Date.add(Date.utc_today(), 5) |> Date.to_iso8601()

    tidbit = %{
      tags: ["logistics", "expedition-planning", "supplies", "maps", "x"],
      status: "in_progress",
      meta: [%{"due_date" => due, "priority" => 2}]
    }

    for width <- [420, 500, 640, 840],
        depth <- [0, 3],
        waiting <- [nil, 2],
        badge <- [%{parent_title: "Write TodoMe spex"}, %{note: "drop to make it a subtask"}] do
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, Theme.height(:row)}})

      opts =
        Map.merge(
          %{
            tidbit: struct(Memelex.TidBit, Map.merge(%{uuid: "u1", title: "child"}, tidbit)),
            variant: :row,
            frame: frame,
            depth: depth,
            waiting: waiting
          },
          badge
        )

      graph = TodoCard.draw(Graph.build(), opts)
      label = "#{width} px row, depth #{depth}, waiting #{inspect(waiting)}, #{inspect(badge)}"

      try do
        assert_no_overlap(graph, width)
      rescue
        e in ExUnit.AssertionError -> flunk("#{label}: #{e.message}")
      end

      for {text, _left, _right, _y} <- placed_texts(graph) do
        refute text in ["↳…", "d…"], "#{label}: a stub #{inspect(text)} is drawn"
      end
    end
  end
end
