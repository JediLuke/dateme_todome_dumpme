defmodule TodoMe.Core.QueryLangTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.QueryLang
  alias TodoMe.TestSupport.TidBitFactory

  defp todo(title, attrs \\ %{}) do
    meta =
      %{}
      |> maybe_put("priority", attrs[:priority])
      |> maybe_put("due_date", attrs[:due])
      |> maybe_put("planned_date", attrs[:planned])

    links = if attrs[:parent], do: [%{uuid: attrs[:parent], kind: "subtask_of"}], else: []

    TidBitFactory.build(%{
      title: title,
      data: attrs[:description] || "",
      status: attrs[:status],
      tags: attrs[:tags] || [],
      meta: [meta],
      links: links
    })
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp titles(todos), do: Enum.map(todos, & &1.title)

  defp run(todos, query), do: QueryLang.run(todos, query, todos)

  test "free text searches title and description, case-insensitively" do
    todos = [todo("Water the FERN", %{description: "by the window"}), todo("Ship it")]

    assert titles(run(todos, "fern")) == ["Water the FERN"]
    assert titles(run(todos, "window")) == ["Water the FERN"]
    assert titles(run(todos, "fern window")) == ["Water the FERN"]
    assert run(todos, "fern ship") == []
  end

  test "free text sees through invisible format characters on either side (QA B-449)" do
    todos = [
      todo("Plan the co\u200Bbalt expedition", %{description: "pack the t\uFEFFent"}),
      todo("Ship it")
    ]

    assert titles(run(todos, "cobalt")) == ["Plan the co\u200Bbalt expedition"]
    assert titles(run(todos, "tent")) == ["Plan the co\u200Bbalt expedition"]
    assert titles(run(todos, "sh\u2060ip")) == ["Ship it"]
    assert run(todos, "cobalts") == []
  end

  test "free text reads a description's links as the pane draws them, not their markup (B-103)" do
    tap_uuid = "11111111-2222-3333-4444-555555555555"
    gone_uuid = "66666666-7777-8888-9999-000000000000"
    note_uuid = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    tap = TidBitFactory.build(%{uuid: tap_uuid, title: "Fix the leaking tap", data: ""})
    gone = TidBitFactory.build(%{uuid: gone_uuid, title: "Binned", data: ""})
    gone = Map.put(gone, :deleted?, true)

    linker =
      todo("Old idea", %{
        description:
          "see [the faucet](memex://#{tap_uuid}) soon, " <>
            "[old words](memex://#{gone_uuid}) and [a note](memex://#{note_uuid})"
      })

    linker = %{linker | links: [%{uuid: note_uuid, kind: "mentions", title: "Reading list"}]}
    todos = [tap, gone, linker]

    # The markup is hidden from the reader, so it can't be what matches.
    assert run(todos, "memex") == []
    assert run(todos, "2222-3333") == []
    # A live TODO reads as its current title; the stored text is stale.
    assert titles(run(todos, "leaking")) == ["Fix the leaking tap", "Old idea"]
    assert run(todos, "faucet") == []
    # A gone target keeps its stored text; another tidbit reads as its title.
    assert titles(run(todos, "words")) == ["Old idea"]
    assert titles(run(todos, "reading")) == ["Old idea"]
    # Plain text around the links still matches.
    assert titles(run(todos, "soon")) == ["Old idea"]
  end

  test "tag: matches exactly, and tokens AND together" do
    todos = [
      todo("a", %{tags: ["home", "urgent"]}),
      todo("b", %{tags: ["home"]}),
      todo("c", %{tags: ["homework"]})
    ]

    assert titles(run(todos, "tag:home")) == ["a", "b"]
    assert titles(run(todos, "tag:home tag:urgent")) == ["a"]
  end

  test "a quoted value keeps its spaces: tags are kept as typed (B-066, Q-004)" do
    todos = [
      todo("a", %{tags: ["deep work"]}),
      todo("b", %{tags: ["deep"]}),
      todo("c", %{tags: ["a, b"]}),
      todo("Fix the leaking tap")
    ]

    assert titles(run(todos, ~s(tag:"deep work"))) == ["a"]
    assert titles(run(todos, ~s(tag:"a, b"))) == ["c"]
    assert titles(run(todos, ~s(tag:deep))) == ["b"]
    assert titles(run(todos, ~s("leaking tap"))) == ["Fix the leaking tap"]
    assert titles(run(todos, ~s(tag:"deep wo))) == []
  end

  # Unquoting used to strip every `"`, so a label with a quote in it could
  # never be matched, not even through the popup's own suggestion (QA B-135).
  test "a tag containing a quote is suggested, and found, whole" do
    todos = [
      todo("a", %{tags: [~s(say "hi")]}),
      todo("b", %{tags: [~s("hi")]}),
      todo("c", %{tags: ["say hi"]}),
      todo("d", %{tags: ["hi"]})
    ]

    vocab = %{tags: [~s(say "hi"), ~s("hi")]}

    for {tag, title} <- [{~s(say "hi"), "a"}, {~s("hi"), "b"}] do
      [{insert, _label, _hint}] =
        QueryLang.suggest("tag:" <> String.slice(tag, 0, 2), %{vocab | tags: [tag]})

      assert titles(run(todos, insert)) == [title], "#{insert} did not find #{inspect(tag)}"
    end

    assert QueryLang.suggest("tag:sa", vocab) |> Enum.map(&elem(&1, 0)) == [~s(tag:"say "hi"")]
    assert titles(run(todos, ~s(tag:"say hi"))) == ["c"]
  end

  test "a tag with a space is suggested quoted, and completes whole (B-066)" do
    vocab = %{tags: ["deep work", "deeper"]}

    inserts = QueryLang.suggest("tag:dee", vocab) |> Enum.map(&elem(&1, 0))
    assert inserts == [~s(tag:"deep work"), "tag:deeper"]

    inserts = QueryLang.suggest(~s(tag:"deep w), vocab) |> Enum.map(&elem(&1, 0))
    assert inserts == [~s(tag:"deep work")]

    assert QueryLang.complete(~s(water tag:"deep w), ~s(tag:"deep work")) ==
             ~s(water tag:"deep work" )
  end

  test "status: covers the vocabulary and untriaged means nil" do
    todos = [
      todo("open", %{}),
      todo("doing", %{status: "in_progress"}),
      todo("done", %{status: "done"})
    ]

    assert titles(run(todos, "status:in_progress")) == ["doing"]
    assert titles(run(todos, "status:untriaged")) == ["open"]
    assert titles(run(todos, "is:done")) == ["done"]
  end

  test "facet names and their keyword values ignore case; tags stay exact (B-063)" do
    todos = [
      todo("open", %{tags: ["Home"]}),
      todo("doing", %{status: "in_progress"}),
      todo("done", %{status: "done"})
    ]

    # The cards say "Done" and "In progress": typing what they show works.
    assert titles(run(todos, "status:Done")) == ["done"]
    assert titles(run(todos, "Status:IN_PROGRESS")) == ["doing"]
    assert titles(run(todos, "IS:done")) == ["done"]
    assert titles(run(todos, "TAG:Home")) == ["open"]
    assert run(todos, "tag:home") == []
  end

  test "a status typed as the cards print it, quoted or hyphenated, is that status (QA B-357)" do
    todos = [
      todo("open", %{}),
      todo("doing", %{status: "in_progress"}),
      todo("done", %{status: "done"})
    ]

    assert titles(run(todos, ~s(status:"In progress"))) == ["doing"]
    assert titles(run(todos, ~s(status:"in progress"))) == ["doing"]
    assert titles(run(todos, "status:in-progress")) == ["doing"]
    # Quotes group words; around one word they change nothing, as for `tag:`.
    assert titles(run(todos, ~s(status:"done"))) == ["done"]
    assert titles(run(todos, ~s(is:"open"))) == ["open", "doing"]
    # Two words with no quotes are still a facet and a word: no status
    # "in", so free text that matches nothing.
    assert run(todos, "status:in progress") == []
  end

  test "priority comparisons, and none" do
    todos = [todo("p1", %{priority: 1}), todo("p8", %{priority: 8}), todo("bare", %{})]

    assert titles(run(todos, "priority:<=3")) == ["p1"]
    assert titles(run(todos, "priority:>=8")) == ["p8"]
    assert titles(run(todos, "priority:8")) == ["p8"]
    assert titles(run(todos, "priority:none")) == ["bare"]
  end

  test "due dates: today, overdue, before, within days, none" do
    today = TodoMe.Core.Clock.today()

    todos = [
      todo("today", %{due: today}),
      todo("past", %{due: Date.add(today, -3)}),
      todo("past done", %{due: Date.add(today, -3), status: "done"}),
      todo("soon", %{due: Date.add(today, 5)}),
      todo("soon done", %{due: Date.add(today, 5), status: "done"}),
      todo("day 7", %{due: Date.add(today, 7)}),
      todo("far", %{due: Date.add(today, 40)}),
      todo("never", %{})
    ]

    assert titles(run(todos, "due:today")) == ["today"]
    # overdue excludes terminal records, matching the preset
    assert titles(run(todos, "due:overdue")) == ["past"]
    # `<7d` is "due before today+7, still to do": the overdue open TODO is
    # in, day 7 itself and anything done or cancelled are out (QA B-062).
    assert titles(run(todos, "due:<7d")) |> Enum.sort() == ["past", "soon", "today"]
    assert titles(run(todos, "due:none")) == ["never"]

    assert titles(run(todos, "due:<#{Date.add(today, 10) |> Date.to_iso8601()}")) |> Enum.sort() ==
             ["day 7", "past", "past done", "soon", "soon done", "today"]

    # An exact day, as the card prints it, is that day, done or not (QA B-137).
    assert titles(run(todos, "due:#{Date.add(today, 5) |> Date.to_iso8601()}")) |> Enum.sort() ==
             ["soon", "soon done"]

    assert titles(run(todos, "due:2026-02-30")) == []
  end

  test "date: reads due-or-planned, the action date" do
    today = TodoMe.Core.Clock.today()

    todos = [
      todo("due", %{due: today}),
      todo("planned", %{planned: today}),
      todo("neither", %{})
    ]

    assert titles(run(todos, "date:today")) |> Enum.sort() == ["due", "planned"]
  end

  test "date: ranges match either date; overdue and none keep the action date (Q-018)" do
    today = TodoMe.Core.Clock.today()
    # The day before this week began. A fixed `today - 3` fell inside the
    # week (it starts on Sunday) every Wednesday to Saturday.
    past = Date.add(TodoMe.Core.Dates.week_range(today).start, -1)

    todos = [
      # Due after this week ends (a week is at most 6 days past today).
      todo("planned today", %{due: Date.add(today, 10), planned: today}),
      todo("planned past", %{due: Date.add(today, 10), planned: past}),
      todo("far", %{due: Date.add(today, 40)})
    ]

    assert titles(run(todos, "date:today")) == ["planned today"]
    assert titles(run(todos, "date:this_week")) == ["planned today"]
    assert titles(run(todos, "date:this_month")) |> Enum.sort() == month_titles(today, past)

    assert titles(run(todos, "date:<7d")) |> Enum.sort() == ["planned past", "planned today"]

    assert titles(run(todos, "date:<#{Date.add(today, 1) |> Date.to_iso8601()}")) |> Enum.sort() ==
             ["planned past", "planned today"]

    # Due wins for overdue: neither is late, whatever was planned.
    assert run(todos, "date:overdue") == []
    assert run(todos, "date:none") == []
  end

  # A week plan names its Sunday, which is past all week; it is late only
  # once its week is over, as its card and `is:overdue` say (QA B-268).
  # On a Sunday the plan's Sunday is today, so this can't be red then.
  test "overdue calls this week's plan on time and last week's late" do
    sunday = TodoMe.Core.Dates.week_range().start
    week = &%{"the_week_beginning_on" => Date.to_iso8601(&1)}

    todos = [
      todo("this week", %{planned: week.(sunday)}),
      todo("last week", %{planned: week.(Date.add(sunday, -7))})
    ]

    assert titles(run(todos, "is:overdue")) == ["last week"]
    assert titles(run(todos, "planned:overdue")) == ["last week"]
    assert titles(run(todos, "date:overdue")) == ["last week"]
  end

  # A week plan covers its whole week, so This month takes a week that began
  # in the month before: the week of Sep 27 is planned for Oct 1-3 too (QA
  # B-365). In a month that starts on a Sunday the first can't be red; the
  # week before it always guards the edge.
  test "this_month takes a week plan that began in the month before" do
    sunday = Date.beginning_of_week(Date.beginning_of_month(TodoMe.Core.Clock.today()), :sunday)
    week = &%{"the_week_beginning_on" => Date.to_iso8601(&1)}

    todos = [
      todo("week of the 1st", %{planned: week.(sunday)}),
      todo("week before it", %{planned: week.(Date.add(sunday, -7))})
    ]

    assert titles(run(todos, "date:this_month")) == ["week of the 1st"]
    assert titles(run(todos, "planned:this_month")) == ["week of the 1st"]
    assert titles(TodoMe.Core.Query.apply(todos, :this_month)) == ["week of the 1st"]
  end

  # This month holds today's plan, and the day-10 due date when the month
  # reaches that far; the day-40 one never fits.
  defp month_titles(today, past) do
    %{start: first, end: last} = TodoMe.Core.Dates.month_range(today)
    in_month? = &(Date.compare(&1, first) != :lt and Date.compare(&1, last) != :gt)

    [
      "planned today",
      if(in_month?.(Date.add(today, 10)) or in_month?.(past), do: "planned past")
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.sort()
  end

  test "has: and is:subtask read the relationship spellings" do
    parent = todo("parent", %{})
    child = todo("child", %{parent: parent.uuid})
    loner = todo("loner", %{description: "words"})
    todos = [parent, child, loner]

    assert titles(run(todos, "has:subtasks")) == ["parent"]
    assert titles(run(todos, "is:subtask")) == ["child"]
    assert titles(run(todos, "has:description")) == ["loner"]
  end

  test "is:waiting finds open TODOs with an open blocker (QA B-275 piece 7)" do
    blocker = todo("blocker", %{})
    done_blocker = todo("done blocker", %{status: "done"})
    waits = %{todo("waits", %{}) | links: [%{uuid: blocker.uuid, kind: "blocked_by"}]}

    # A done blocker doesn't count, nor does a finished TODO's open one.
    waits_on_done = %{
      todo("waits on done", %{})
      | links: [%{uuid: done_blocker.uuid, kind: "blocked_by"}]
    }

    finished = %{
      todo("finished", %{status: "done"})
      | links: [%{uuid: blocker.uuid, kind: "blocked_by"}]
    }

    todos = [blocker, done_blocker, waits, waits_on_done, finished]

    assert titles(run(todos, "is:waiting")) == ["waits"]
    assert titles(run(todos, "is:waiting wai")) == ["waits"]
    assert titles(run(todos, "is:blocked")) == []
    assert "is:waiting" in Enum.map(QueryLang.suggest("is:wa"), &elem(&1, 0))
  end

  test "limits apply after filters" do
    todos = [
      todo("p3", %{priority: 3}),
      todo("p1", %{priority: 1}),
      todo("p2 done", %{priority: 2, status: "done"}),
      todo("bare", %{})
    ]

    assert titles(run(todos, "top:2")) == ["p1", "p3"]
    assert titles(run(todos, "is:open top:1")) == ["p1"]
  end

  test "malformed tokens degrade to free text, never an error" do
    todos = [todo("priority:soon is the title", %{}), todo("other", %{})]

    # `priority:soon` is not a priority — it becomes a text search that
    # happens to match a title containing it.
    assert titles(run(todos, "priority:soon")) == ["priority:soon is the title"]
    assert run(todos, "due:whenever") == []
    assert titles(run(todos, "")) |> length() == 2
  end

  test "a known facet with no value yet filters nothing (B-057)" do
    todos = [todo("water the plants", %{tags: ["home"]}), todo("other", %{})]

    # Clicking the `tag:` suggestion leaves exactly this in the bar; the
    # list must not blank while the user picks a value.
    for facet <- ~w(tag status priority due planned date has is top newest oldest random) do
      assert length(run(todos, facet <> ":")) == 2, "#{facet}: blanked the list"
    end

    assert titles(run(todos, "water tag:")) == ["water the plants"]
    assert run(todos, "tag:") |> length() == 2
    # An unknown word ending in a colon is still just text.
    assert run(todos, "http:") == []
  end

  test "the preset queries reproduce their presets" do
    today = TodoMe.Core.Clock.today()

    todos = [
      todo("overdue", %{due: Date.add(today, -1), priority: 2}),
      todo("done", %{status: "done", priority: 1}),
      todo("untriaged", %{}),
      todo("high", %{priority: 3, status: "in_progress"})
    ]

    # is:open == :active
    assert titles(run(todos, "is:open")) |> Enum.sort() ==
             ["high", "overdue", "untriaged"]

    # priority:<=8 == :high_priority
    assert titles(run(todos, "priority:<=8")) |> Enum.sort() == ["done", "high", "overdue"]

    # is:untriaged == :needs_triage (no status, no priority)
    assert titles(run(todos, "is:untriaged")) == ["untriaged"]
  end
end

defmodule TodoMe.Core.QueryLangSuggestTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.QueryLang

  test "an empty bar offers the facets" do
    suggestions = QueryLang.suggest("")

    assert {"tag:", "tag:", "filter by label"} in suggestions
    assert Enum.any?(suggestions, fn {insert, _l, _h} -> insert == "due:" end)
    assert length(suggestions) <= 8
  end

  test "between terms: after a word and a space, outside quotes (QA B-136)" do
    assert QueryLang.between_terms?("water ")
    assert QueryLang.between_terms?("status:blocked ")
    assert QueryLang.between_terms?(~s(tag:"deep work" ))
    refute QueryLang.between_terms?("")
    refute QueryLang.between_terms?("   ")
    refute QueryLang.between_terms?("water")
    refute QueryLang.between_terms?("water t")
    refute QueryLang.between_terms?(~s(tag:"deep ))
  end

  test "a typed space offers nothing; a completed one reopens the facets (QA B-136)" do
    assert QueryLang.suggest("water ", %{}, typed?: true) == []
    assert QueryLang.suggest("status:blocked ", %{}, typed?: true) == []

    assert {"tag:", "tag:", "filter by label"} in QueryLang.suggest("status:blocked ", %{},
             facets?: true
           )

    assert {"tag:", "tag:", "filter by label"} in QueryLang.suggest("", %{}, typed?: true)
    assert [{"tag:", _, _}] = QueryLang.suggest("water ta", %{}, typed?: true)

    inserts =
      QueryLang.suggest(~s(tag:"deep ), %{tags: ["deep work"]}, typed?: true)
      |> Enum.map(&elem(&1, 0))

    assert inserts == [~s(tag:"deep work")]
  end

  test "after a completed token one row offers the facets until asked (QA Q-032)" do
    add_filter = [{:add_filter, "+ add a filter", ""}]
    assert QueryLang.suggest("status:blocked ") == add_filter
    assert QueryLang.suggest(~s(tag:"deep work" ), %{tags: ["deep work"]}) == add_filter
    assert QueryLang.suggest("status:blocked ", %{}, facets?: true) |> length() == 8
    # An empty bar, a facet waiting for its value, and a typed space are as before.
    assert {"tag:", "tag:", "filter by label"} in QueryLang.suggest("")
    assert [{"status:blocked", _, _}] = QueryLang.suggest("status:b")
    assert QueryLang.suggest("water ", %{}, typed?: true) == []
  end

  test "a bare fragment narrows facets by prefix" do
    assert [{"priority:", _, _}] = QueryLang.suggest("pr")
    assert [{"tag:", _, _}] = QueryLang.suggest("water ta")
  end

  # `oldest:` and `random:` parsed, and their Filter presets write them, yet
  # typing "ol" or "ra" offered nothing (QA B-354).
  test "every facet is offered once its first letters are typed (QA B-354)" do
    for facet <- ~w(tag status priority due planned date has is top newest oldest random) do
      inserts = QueryLang.suggest(String.slice(facet, 0, 2)) |> Enum.map(&elem(&1, 0))
      assert (facet <> ":") in inserts, "#{facet}: not offered for its first two letters"
    end

    # The empty bar's eight rows are unchanged.
    assert QueryLang.suggest("") |> Enum.map(&elem(&1, 0)) ==
             ~w(tag: status: priority: due: planned: date: has: is:)
  end

  test "after the colon, values narrow — tags from the live vocabulary" do
    vocab = %{tags: ["home", "homework", "urgent"]}

    inserts = QueryLang.suggest("tag:ho", vocab) |> Enum.map(&elem(&1, 0))
    assert inserts == ["tag:home", "tag:homework"]

    inserts = QueryLang.suggest("status:d") |> Enum.map(&elem(&1, 0))
    assert inserts == ["status:done"]
  end

  # The vocabulary is the user's and has no size: the popup scrolls through
  # it, so `tag:` must offer every label, not the first eight (QA B-363).
  test "tag: offers every matching label, past eight; facets stop at eight" do
    tags = for n <- 1..12, do: "label-#{String.pad_leading("#{n}", 2, "0")}"

    inserts = QueryLang.suggest("tag:", %{tags: tags}) |> Enum.map(&elem(&1, 0))
    assert inserts == Enum.map(tags, &("tag:" <> &1))
    assert QueryLang.suggest("tag:lab", %{tags: tags}) |> length() == 12
    assert QueryLang.suggest("") |> length() == 8
  end

  # A token typed in full has nothing left to complete; echoing it back drew
  # a one-row popup over the list's first row (QA B-079).
  test "a token typed in full is not offered back as its own suggestion" do
    assert QueryLang.suggest("due:<7d") == []
    assert QueryLang.suggest("water status:done") == []
    assert QueryLang.suggest(~s(tag:"deep work"), %{tags: ["deep work"]}) == []

    inserts =
      QueryLang.suggest("tag:home", %{tags: ["home", "homework"]}) |> Enum.map(&elem(&1, 0))

    assert inserts == ["tag:homework"]

    assert [{"due:<7d", _, _}] = QueryLang.suggest("due:<7")
  end

  # The parser reads `status:Done` and `status:"done"` (QA B-063, B-357), so
  # the popup must offer values for what it accepts; a capital or an opening
  # quote left it empty (QA B-358).
  test "values are offered whatever the case, and after an opening quote" do
    inserts = &(QueryLang.suggest(&1) |> Enum.map(fn {insert, _l, _h} -> insert end))

    assert inserts.("status:D") == ["status:done"]
    assert inserts.("Status:d") == ["status:done"]
    assert inserts.("IS:WA") == ["is:waiting"]
    assert "status:in_progress" in inserts.(~s(status:"))
    assert inserts.(~s(status:"bl)) == ["status:blocked"]
    assert inserts.(~s(water priority:"<=)) == ["priority:<=3", "priority:<=8"]
    assert inserts.(~s(status:"In p)) == ["status:in_progress"]

    tags = &(QueryLang.suggest(&1, %{tags: ["home"]}) |> Enum.map(fn {i, _l, _h} -> i end))
    assert tags.("Tag:ho") == ["tag:home"]

    # A value typed in full, in any of those forms, is still not echoed back.
    assert QueryLang.suggest("status:Done") == []
    assert QueryLang.suggest(~s(status:"done")) == []
    assert QueryLang.suggest(~s(status:"done)) == []
    assert QueryLang.suggest(~s(status:"In progress")) == []
  end

  # The parser reads `Tag:home` and `IS:open` (QA B-063), so a facet's name
  # must be offered whatever its case too; only `t` found `tag:` (QA B-387).
  test "facets are offered whatever the case of the typed start" do
    inserts = &(QueryLang.suggest(&1) |> Enum.map(fn {insert, _l, _h} -> insert end))

    assert inserts.("T") == ["tag:", "top:"]
    assert inserts.("St") == ["status:"]
    assert inserts.("water PRI") == ["priority:"]
    assert inserts.("Is") == ["is:"]
    assert QueryLang.complete("water St", "status:") == "water status:"
  end

  test "a completed token followed by a space offers facets again, once asked (QA Q-032)" do
    suggestions = QueryLang.suggest("tag:home ", %{}, facets?: true)
    assert Enum.any?(suggestions, fn {insert, _l, _h} -> insert == "status:" end)
  end

  test "complete replaces only the trailing fragment" do
    assert QueryLang.complete("water ta", "tag:") == "water tag:"
    assert QueryLang.complete("water tag:ho", "tag:home") == "water tag:home "
    assert QueryLang.complete("", "status:") == "status:"
    assert QueryLang.complete("tag:home ", "status:") == "tag:home status:"
  end
end
