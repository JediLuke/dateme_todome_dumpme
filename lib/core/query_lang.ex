defmodule TodoMe.Core.QueryLang do
  @moduledoc """
  The query bar's language: `facet:value` tokens plus free text.

      tag:home status:in_progress priority:<=3 due:<7d water the

  Tokens AND together; free text searches titles and descriptions the way
  the plain search always has. A malformed token is treated as free text —
  a query bar must never error at the user, only match nothing or match
  loosely.

  ## Why every preset is expressible

  The filter dropdown's presets write their query into this language when
  chosen, so the bar is the *single* source of filtering truth — the answer
  to "what do the dropdown and the search box do when they combine?" is
  that they no longer do: the dropdown is a menu of queries. That forces
  the language to cover the limit-shaped presets too, hence `top:`,
  `newest:`, `oldest:` and `random:`.

  ## Grammar

  | Facet | Values |
  |---|---|
  | `tag:` | any tag, exact |
  | `status:` | `untriaged`, `in_progress`, `blocked`, `done`, `cancelled` |
  | `priority:` | `3`, `<=3`, `>=8`, `none` |
  | `due:` / `planned:` | `today`, `overdue`, `none`, `<7d`, `<2026-09-15` |
  | `date:` | the same plus `this_week`, `this_month`: either date in range |
  | `has:` | `due`, `planned`, `description`, `subtasks` |
  | `is:` | `open`, `done`, `blocked`, `waiting`, `overdue`, `untriaged`, `subtask` |
  | `top:` / `newest:` / `oldest:` / `random:` | a positive integer |

  `<7d` means still to do and due before today+7: overdue included, day 7
  and anything done or cancelled left out. `<2026-09-15` is a plain cutoff.

  Filters apply before limits, whatever order they were typed in. Double
  quotes group words: `tag:"deep work"` (tags keep spaces and commas as
  typed, QA Q-004), `status:"In progress"` (as the cards print it), and
  `"leaking tap"` searches for the phrase.
  """

  import Kernel, except: [apply: 3]

  alias TodoMe.Core.{Blockers, Dates, Links, Query, Status, Subtasks}

  @statuses Status.all()

  @doc "Parses a query string into `%{filters: [...], limits: [...], text: [...]}`."
  def parse(nil), do: %{filters: [], limits: [], text: []}

  def parse(query) when is_binary(query) do
    query
    |> words()
    |> Enum.reduce(%{filters: [], limits: [], text: []}, fn word, acc ->
      case token(word) do
        {:filter, filter} -> %{acc | filters: acc.filters ++ [filter]}
        {:limit, limit} -> %{acc | limits: acc.limits ++ [limit]}
        :text -> %{acc | text: acc.text ++ [unquote_value(word)]}
        :pending -> acc
      end
    end)
  end

  @doc """
  Applies a parsed query to a list of TODOs.

  `all` is the full collection, passed separately because `has:subtasks`
  and `is:subtask` are relationships — a TODO's children live in other
  records.

  `opts` takes `seed:`, which makes `random:` draw the same sample each time
  it is given the same seed; without one every call draws afresh.
  """
  def apply(todos, parsed, all, opts \\ [])

  def apply(todos, %{filters: [], limits: [], text: []}, _all, _opts), do: todos

  def apply(todos, %{filters: filters, limits: limits, text: text}, all, opts) do
    parent_uuids = Subtasks.parent_uuids(all)
    # Only `is:waiting` needs the blocker counts, so only it pays for them.
    waiting = if {:is, :waiting} in filters, do: Blockers.waiting_counts(all), else: %{}
    titles = if text == [], do: %{}, else: link_titles(all)
    seed = Keyword.get(opts, :seed)

    todos
    |> Enum.filter(fn tidbit ->
      Enum.all?(filters, &matches?(&1, tidbit, parent_uuids, waiting)) and
        matches_text?(tidbit, text, titles)
    end)
    |> then(fn filtered -> Enum.reduce(limits, filtered, &apply_limit(&1, &2, seed)) end)
  end

  @doc "Convenience: parse and apply in one step."
  def run(todos, query, all, opts \\ []), do: apply(todos, parse(query), all, opts)

  @doc """
  Completion suggestions for the bar's current text — the discoverability
  half of the language. Returns `[{insert, label, hint}]`: `insert` is the
  full replacement for the trailing fragment, `label` what the row shows,
  `hint` the muted explanation beside it.

  Two stages, like the tags field: a bare fragment offers facets; a
  `facet:partial` fragment offers that facet's values, narrowed. `vocab` is
  `%{tags: [...]}` — the live tag vocabulary is the only dynamic part.
  Facets stop at eight rows; `tag:` offers every label it matches, which
  the popup scrolls through (QA B-363).

  `typed?: true` says the text was typed rather than completed: a typed
  space ends a term, and the facets would only cover the results it found
  (QA B-136). After a completion the results show, under one
  `{:add_filter, label, ""}` row that the bar turns into the facets when
  pressed, so a query stays assemblable by mouse alone (QA Q-032);
  `facets?: true` is that press.
  """
  def suggest(text, vocab \\ %{}, opts \\ []) do
    cond do
      not between_terms?(text) -> suggest_fragment(text, vocab)
      Keyword.get(opts, :typed?, false) -> []
      Keyword.get(opts, :facets?, false) -> suggest_fragment(text, vocab)
      true -> [{:add_filter, "+ add a filter", ""}]
    end
  end

  defp suggest_fragment(text, vocab) do
    fragment =
      if text == "" or (String.ends_with?(text, " ") and not open_quote?(text)),
        do: "",
        else: text |> words() |> List.last()

    case String.split(fragment, ":", parts: 2) do
      [facet, partial] -> value_suggestions(String.downcase(facet), partial, vocab)
      # A facet's name in any case, as the parser reads it (QA B-387).
      [bare] -> bare |> String.downcase() |> facet_suggestions() |> Enum.take(8)
    end
    # A token typed in full has nothing left to complete (QA B-079), in
    # whatever case or quoting the parser reads it (QA B-358).
    |> Enum.reject(fn {insert, _label, _hint} -> insert in [fragment, typed_value(fragment)] end)
  end

  # A `facet:value` fragment as its suggestion would read: the parser
  # ignores the case of a facet and of its keyword values, and their
  # wrapping quotes (QA B-063, B-357); a tag keeps its case.
  defp typed_value(fragment) do
    case String.split(fragment, ":", parts: 2) do
      [facet, value] ->
        case String.downcase(facet) do
          "tag" -> "tag:" <> quote_value(unquote_value(value))
          facet -> facet <> ":" <> keyword_needle(value)
        end

      [_bare] ->
        fragment
    end
  end

  # Hints sized to the popup row — a clipped hint teaches less than a
  # shorter one.
  @facet_hints [
    {"tag:", "filter by label"},
    {"status:", "untriaged, in_progress, blocked…"},
    {"priority:", "3, <=3, >=8, none — low is urgent"},
    {"due:", "today, overdue, <7d, <ISO, none"},
    {"planned:", "same values, planned date"},
    {"date:", "due-or-planned + this_week/month"},
    {"has:", "due, planned, description, subtasks"},
    {"is:", "open, done, waiting, subtask…"},
    {"top:", "the N most urgent"},
    {"newest:", "the N most recent"},
    # Past the empty bar's eight rows, but typing "ol" or "ra" must still
    # find them: their Filter presets write them (QA B-354).
    {"oldest:", "the N least recent"},
    {"random:", "a sample of N"}
  ]

  defp facet_suggestions(fragment) do
    @facet_hints
    |> Enum.filter(fn {facet, _hint} -> String.starts_with?(facet, fragment) end)
    |> Enum.map(fn {facet, hint} -> {facet, facet, hint} end)
  end

  @facet_values %{
    "status" => ["untriaged", "in_progress", "blocked", "done", "cancelled"],
    "priority" => ["1", "<=3", "<=8", ">=8", "none"],
    "due" => ["today", "overdue", "<7d", "none"],
    "planned" => ["today", "overdue", "<7d", "none"],
    "date" => ["today", "overdue", "<7d", "this_week", "this_month", "none"],
    "has" => ["due", "planned", "description", "subtasks"],
    "is" => ["open", "done", "blocked", "waiting", "overdue", "untriaged", "subtask"],
    "top" => ["10", "25"],
    "newest" => ["20"],
    "oldest" => ["20"],
    "random" => ["20"]
  }

  defp value_suggestions("tag", partial, vocab) do
    needle = partial |> unquote_value() |> String.downcase()

    vocab
    |> Map.get(:tags, [])
    |> Enum.filter(&(needle == "" or String.contains?(String.downcase(&1), needle)))
    |> Enum.map(&{"tag:" <> quote_value(&1), "tag:" <> &1, ""})
  end

  # What the parser accepts the popup offers: `status:D` and `status:"`
  # narrow as `status:d` does (QA B-358).
  defp value_suggestions(facet, partial, _vocab) do
    needle = keyword_needle(partial)

    @facet_values
    |> Map.get(facet, [])
    |> Enum.filter(&String.starts_with?(&1, needle))
    |> Enum.map(&{facet <> ":" <> &1, facet <> ":" <> &1, ""})
  end

  # A keyword value as the popup lists it: lower case, unquoted, and with
  # the cards' "In progress" spelt `in_progress`.
  defp keyword_needle(value),
    do: value |> unquote_value() |> String.downcase() |> String.replace([" ", "-"], "_")

  @doc """
  True when `text` has ended a term and not begun the next: it holds
  something and its last character is a space outside any quote.
  """
  def between_terms?(text),
    do: String.trim(text) != "" and String.ends_with?(text, " ") and not open_quote?(text)

  @doc "Replaces the trailing fragment of `text` with `insert`."
  def complete(text, insert) do
    base =
      if text == "" or (String.ends_with?(text, " ") and not open_quote?(text)) do
        text
      else
        text |> words() |> Enum.drop(-1) |> Enum.join(" ") |> then(&(&1 <> " "))
      end

    trailing = if String.ends_with?(insert, ":"), do: "", else: " "
    String.trim_leading(base <> insert <> trailing)
  end

  # ── tokenising ─────────────────────────────────────────────────────────────

  # Whitespace splits words, except inside double quotes; an unclosed quote
  # runs to the end, so a value still being typed stays one fragment.
  defp words(text), do: ~r/(?:[^\s"]+|"[^"]*(?:"|$))+/u |> Regex.scan(text) |> List.flatten()

  defp open_quote?(text),
    do: text |> String.graphemes() |> Enum.count(&(&1 == ~s("))) |> rem(2) == 1

  # Only the wrapping quotes go: a label may hold a `"` of its own, and
  # stripping every one made it unmatchable (QA B-135).
  defp unquote_value(value),
    do: value |> String.replace_prefix(~s("), "") |> String.replace_suffix(~s("), "")

  defp quote_value(value) do
    if String.match?(value, ~r/[\s"]/u), do: ~s("#{value}"), else: value
  end

  # A known facet still waiting for its value (`tag:`, exactly what clicking
  # a facet suggestion leaves in the bar) filters nothing yet, rather than
  # blanking the list as free text no title contains.
  @facets ~w(tag status priority due planned date has is top newest oldest random)

  # Facet names and their keyword values ignore case — the cards say "Done",
  # so `status:Done` must work (QA B-063). A tag's value stays exact.
  defp token(word) do
    case String.split(word, ":", parts: 2) do
      [facet, value] -> facet_token_ci(String.downcase(facet), value)
      _no_colon -> :text
    end
  end

  defp facet_token_ci(facet, "") when facet in @facets, do: :pending
  defp facet_token_ci(_facet, ""), do: :text
  defp facet_token_ci("tag", value), do: facet_token("tag", unquote_value(value))
  # Quotes group words for every facet, not only `tag:` (QA B-357).
  defp facet_token_ci(facet, value),
    do: facet_token(facet, value |> unquote_value() |> String.downcase())

  defp facet_token("tag", value), do: {:filter, {:tag, value}}

  defp facet_token("status", value) when value in @statuses,
    do: {:filter, {:status, value}}

  # The cards and the Status list print "In progress" (QA B-357).
  defp facet_token("status", value) when value in ["in progress", "in-progress"],
    do: {:filter, {:status, "in_progress"}}

  defp facet_token("status", "untriaged"), do: {:filter, {:status, nil}}

  defp facet_token("priority", "none"), do: {:filter, {:priority, :none}}

  defp facet_token("priority", "<=" <> n), do: int_filter(n, &{:priority, {:lte, &1}})
  defp facet_token("priority", ">=" <> n), do: int_filter(n, &{:priority, {:gte, &1}})
  defp facet_token("priority", n), do: int_filter(n, &{:priority, {:eq, &1}})

  defp facet_token(facet, value) when facet in ["due", "planned", "date"] do
    field = String.to_existing_atom(facet)

    case date_value(value) do
      nil -> :text
      parsed -> {:filter, {:date, field, parsed}}
    end
  end

  defp facet_token("has", value) when value in ["due", "planned", "description", "subtasks"],
    do: {:filter, {:has, String.to_existing_atom(value)}}

  defp facet_token("is", "open"), do: {:filter, {:is, :open}}
  defp facet_token("is", "done"), do: {:filter, {:status, "done"}}
  defp facet_token("is", "blocked"), do: {:filter, {:status, "blocked"}}
  defp facet_token("is", "overdue"), do: {:filter, {:is, :overdue}}
  defp facet_token("is", "untriaged"), do: {:filter, {:is, :untriaged}}
  defp facet_token("is", "subtask"), do: {:filter, {:is, :subtask}}
  defp facet_token("is", "waiting"), do: {:filter, {:is, :waiting}}

  defp facet_token(limit, n) when limit in ["top", "newest", "oldest", "random"],
    do: int_filter(n, &{String.to_existing_atom(limit), &1}, :limit)

  defp facet_token(_unknown_facet, _value), do: :text

  defp int_filter(string, build, kind \\ :filter) do
    case Integer.parse(string) do
      {n, ""} when n > 0 -> {kind, build.(n)}
      _not_an_int -> :text
    end
  end

  defp date_value("today"), do: :today
  defp date_value("overdue"), do: :overdue
  defp date_value("none"), do: :none
  defp date_value("this_week"), do: :this_week
  defp date_value("this_month"), do: :this_month

  defp date_value("<" <> rest) do
    case Integer.parse(rest) do
      {days, "d"} when days > 0 ->
        {:within_days, days}

      _not_days ->
        case Date.from_iso8601(rest) do
          {:ok, date} -> {:before, date}
          _bad -> nil
        end
    end
  end

  # A bare ISO day is that day: the cards print dates this way, so
  # `due:2026-10-19` must not fall through to free text (QA B-137).
  defp date_value(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> {:on, date}
      _bad -> nil
    end
  end

  # ── matching ───────────────────────────────────────────────────────────────

  # `is:waiting`: an open TODO with an open blocker, as the badge counts it
  # (QA B-275 piece 7). The rest need only the parent set.
  defp matches?({:is, :waiting}, tidbit, _parents, waiting),
    do: Map.has_key?(waiting, tidbit.uuid) and not terminal?(tidbit)

  defp matches?(filter, tidbit, parents, _waiting), do: matches?(filter, tidbit, parents)

  defp matches?({:tag, tag}, tidbit, _parents), do: tag in (tidbit.tags || [])

  defp matches?({:status, status}, tidbit, _parents), do: tidbit.status == status

  defp matches?({:priority, :none}, tidbit, _parents),
    do: is_nil(Query.int_priority(tidbit))

  defp matches?({:priority, {op, n}}, tidbit, _parents) do
    case Query.int_priority(tidbit) do
      nil -> false
      priority when op == :eq -> priority == n
      priority when op == :lte -> priority <= n
      priority when op == :gte -> priority >= n
    end
  end

  # `date:` ranges match when either date falls inside them; `overdue` and
  # `none` keep the action date, due before planned (QA Q-018).
  defp matches?({:date, :date, condition}, tidbit, parents)
       when condition not in [:overdue, :none] do
    matches?({:date, :due, condition}, tidbit, parents) or
      matches?({:date, :planned, condition}, tidbit, parents)
  end

  # A plan's range is its whole span, so a week plan that began last month
  # is in This month (QA B-365).
  defp matches?({:date, :planned, range}, tidbit, _parents)
       when range in [:this_week, :this_month] do
    case Dates.planned_span(tidbit) do
      nil -> false
      span -> Dates.overlaps?(span, range_of(range))
    end
  end

  defp matches?({:date, field, condition}, tidbit, _parents) do
    date = field_date(tidbit, field)

    case condition do
      :none -> is_nil(date)
      _needs_date when is_nil(date) -> false
      :today -> date == TodoMe.Core.Clock.today()
      :overdue -> late?(tidbit, field, date) and not terminal?(tidbit)
      :this_week -> in_range?(date, Dates.week_range())
      :this_month -> in_range?(date, Dates.month_range())
      # "due in under N days": strictly before today+N, overdue included,
      # nothing done or cancelled (QA B-062, Q-017).
      {:within_days, days} -> within_days?(date, days) and not terminal?(tidbit)
      {:before, cutoff} -> Date.compare(date, cutoff) == :lt
      {:on, day} -> date == day
    end
  end

  defp matches?({:has, :due}, tidbit, _parents),
    do: tidbit |> Dates.due_date() |> Dates.to_date() != nil

  defp matches?({:has, :planned}, tidbit, _parents),
    do: tidbit |> Dates.planned_date() |> Dates.to_date() != nil

  defp matches?({:has, :description}, tidbit, _parents),
    do: is_binary(tidbit.data) and String.trim(tidbit.data) != ""

  defp matches?({:has, :subtasks}, tidbit, parents), do: tidbit.uuid in parents

  defp matches?({:is, :open}, tidbit, _parents), do: not terminal?(tidbit)

  defp matches?({:is, :overdue}, tidbit, _parents),
    do: Dates.overdue?(tidbit) and not terminal?(tidbit)

  defp matches?({:is, :untriaged}, tidbit, _parents),
    do: is_nil(tidbit.status) and is_nil(Query.int_priority(tidbit))

  defp matches?({:is, :subtask}, tidbit, _parents),
    do: Subtasks.parent_uuid(tidbit) != nil

  defp matches_text?(_tidbit, [], _titles), do: true

  defp matches_text?(tidbit, words, titles) do
    haystack = searchable("#{tidbit.title} #{readable_description(tidbit, titles)}")
    Enum.all?(words, &String.contains?(haystack, searchable(&1)))
  end

  # Case-insensitive, and blind to invisible format characters (a zero-width
  # space, a BOM, a direction mark), so "cobalt" finds a "co\u200Bbalt"
  # another client stored or a paste brought in (QA B-449).
  defp searchable(text), do: text |> String.replace(~r/\p{Cf}/u, "") |> String.downcase()

  # A description is searched as the details pane draws it (QA B-103), never
  # its `(memex://uuid)` markup: a link to a live TODO reads as that TODO's
  # current title, one to a deleted TODO as its stored text, and one to a
  # uuid the collection doesn't hold as the title the TODO's own links give
  # it (another memex tidbit). Keep in step with the pane's `link_run/4`.
  defp readable_description(tidbit, titles) do
    Links.display_text(tidbit.data, fn uuid, stored ->
      case Map.fetch(titles, uuid) do
        {:ok, :deleted} -> stored
        {:ok, title} -> title
        :error -> linked_title(tidbit, uuid) || stored
      end
    end)
  end

  defp link_titles(all) do
    Map.new(all, fn tidbit ->
      {tidbit.uuid,
       if(Map.get(tidbit, :deleted?, false), do: :deleted, else: tidbit.title || "Untitled")}
    end)
  end

  defp linked_title(tidbit, uuid) do
    Enum.find_value(tidbit.links || [], fn
      %{uuid: ^uuid, title: title} when is_binary(title) -> title
      _other -> nil
    end)
  end

  defp field_date(tidbit, :due), do: tidbit |> Dates.due_date() |> Dates.to_date()
  defp field_date(tidbit, :planned), do: tidbit |> Dates.planned_date() |> Dates.to_date()
  defp field_date(tidbit, :date), do: tidbit |> Dates.action_date() |> Dates.to_date()

  # Late by the card's rule: a week plan names its Sunday but is late only
  # once its week is over (QA B-268).
  defp late?(tidbit, :planned, _date), do: Dates.planned_overdue?(tidbit)
  defp late?(tidbit, :date, _date), do: Dates.overdue?(tidbit)
  defp late?(_tidbit, :due, date), do: Date.compare(date, TodoMe.Core.Clock.today()) == :lt

  defp range_of(:this_week), do: Dates.week_range()
  defp range_of(:this_month), do: Dates.month_range()

  # `Dates` ranges are `%{start:, end:}` maps.
  defp in_range?(date, %{start: first, end: last}) do
    Date.compare(date, first) != :lt and Date.compare(date, last) != :gt
  end

  defp within_days?(date, days),
    do: Date.compare(date, Date.add(TodoMe.Core.Clock.today(), days)) == :lt

  defp terminal?(tidbit), do: tidbit.status in ["done", "cancelled"]

  # ── limits, after filters ──────────────────────────────────────────────────

  defp apply_limit({:top, n}, todos, _seed) do
    todos
    |> Enum.reject(&(is_nil(Query.int_priority(&1)) or terminal?(&1)))
    |> Enum.sort_by(&Query.int_priority/1)
    |> Enum.take(n)
  end

  defp apply_limit({:newest, n}, todos, _seed), do: todos |> Query.apply({:newest, n})
  defp apply_limit({:oldest, n}, todos, _seed), do: todos |> Query.apply({:oldest, n})
  defp apply_limit({:random, n}, todos, nil), do: todos |> Query.apply({:random, n})
  defp apply_limit({:random, n}, todos, seed), do: todos |> Query.apply({:random, n, seed})
end
