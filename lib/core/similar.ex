defmodule TodoMe.Core.Similar do
  @moduledoc """
  Existing TODOs whose titles look like a title being typed (QA B-067, INBOX
  U-005), so the New TODO dialog can show likely duplicates.

  Matching is on words and case-insensitive. The last draft word is still
  being typed, so it also matches as a prefix ("call the den" finds "Call the
  dentist"); every draft word forgives one slip of the finger ("dentsit").
  Common short words ("the", "to") never make a match on their own. Every
  TODO is a candidate, done and cancelled included: a done duplicate is worth
  knowing about.

  A title is similar when it matches at least 60% of the draft's real
  words: one of one, both of two, two of three. A last word that matches no
  title at all is left out until it's finished, so starting a new word
  doesn't empty the list under the user's fingers.

  Closest first: the share of the draft's words a title matches, then how
  much of a left-out last word a title word starts with (so "bulk row 156a"
  puts "Bulk row 156" before "Bulk row 001"; two letters or more, so one new
  letter doesn't reorder the list), then how many draft words a title has
  whole rather than by prefix or slip, then the share of the title's words the
  draft accounts for (so "Call mum" beats "Call mum about the boiler and the
  gutters" for the draft "call mum").
  """

  @min_chars 3
  @limit 5

  @stopwords ~w(a an and at by for from in into is it of on or the to with my me our your)

  @doc """
  Up to `:limit` (default #{@limit}) TODOs from `todos` whose titles look like
  `draft`, closest first. A draft shorter than #{@min_chars} characters
  (trimmed) matches nothing. With `open_first: true` (the pickers), a done or
  cancelled TODO comes after open ones that cover as many of the draft's
  words, never after ones that cover fewer (QA B-262).
  """
  def titles(draft, todos, opts \\ [])

  def titles(draft, todos, opts) when is_binary(draft) do
    limit = Keyword.get(opts, :limit, @limit)
    open_first? = Keyword.get(opts, :open_first, false)
    words = words(draft)

    if String.length(String.trim(draft)) < @min_chars do
      []
    else
      candidates = Enum.map(todos, &{&1, words(&1.title)})
      # A draft ending in a space has finished its last word.
      typing = if String.match?(draft, ~r/\s$/u), do: nil, else: List.last(words)
      kept = drop_unfinished(words, typing, candidates)
      left_out = if kept == words, do: nil, else: typing

      candidates
      |> Enum.flat_map(fn {todo, title_words} ->
        case score(kept, typing, title_words) do
          nil ->
            []

          {coverage, exact, precision} ->
            [{{coverage, near_start(left_out, title_words), exact, precision}, todo}]
        end
      end)
      |> Enum.sort_by(fn {{coverage, near_start, exact, precision}, todo} ->
        finished? = open_first? and Map.get(todo, :status) in ["done", "cancelled"]

        {-coverage, finished?, -near_start, -exact, -precision, String.downcase(todo.title || ""),
         todo.uuid}
      end)
      |> Enum.take(limit)
      |> Enum.map(fn {_score, todo} -> todo end)
    end
  end

  def titles(_draft, _todos, _opts), do: []

  @doc """
  `titles/3` for a picker ("make subtask of…", `[[`), where the query is a
  fragment of another TODO's title: a trailing space finishes the last word
  only if that still matches something, else it is read as a slip, so "cob "
  finds what "cob" finds (QA B-195), even when the other words still match
  (B-263: "fix kitchen ta " finds what "fix kitchen ta" finds). The dialog's
  duplicates keep `titles/3`: there "call " must not match "callback". A
  query with no letters or digits ("???", "☕☕☕") matches as plain text
  (B-376).
  """
  def picker_titles(query, todos, opts \\ [])

  def picker_titles(query, todos, opts) when is_binary(query) do
    if words(query) == [],
      do: wordless_titles(String.trim(query), todos, opts),
      else: word_picker_titles(query, todos, opts)
  end

  def picker_titles(_query, _todos, _opts), do: []

  @doc """
  Where `query` first matches `title`, as `{start, length}` in graphemes, or
  nil: the first title word a content word of the query matches, whole, by
  one slip, or by prefix (any query word, as a picker may read "cob " as
  "cob"). A query with no words matches as text, as `picker_titles/3` does.
  A picker row cuts a long title at its edge, so it uses this to show the
  word a TODO was listed for (QA B-382).
  """
  def match_span(query, title) when is_binary(query) and is_binary(title) do
    case words(query) do
      [] ->
        text_span(String.trim(query), title)

      words ->
        wanted = content(words)

        ~r/[\p{L}\p{N}]+/u
        |> Regex.scan(title, return: :index)
        |> Enum.find_value(fn [{at, len}] ->
          word = String.downcase(binary_part(title, at, len))

          if Enum.any?(wanted, &matches_any?(&1, true, [word])),
            do: {String.length(binary_part(title, 0, at)), String.length(word)}
        end)
    end
  end

  def match_span(_query, _title), do: nil

  defp text_span("", _title), do: nil

  defp text_span(query, title) do
    lower = String.downcase(title)

    case :binary.match(lower, String.downcase(query)) do
      {at, len} ->
        {String.length(binary_part(lower, 0, at)), String.length(binary_part(lower, at, len))}

      :nomatch ->
        nil
    end
  end

  defp word_picker_titles(query, todos, opts) do
    trimmed = String.trim_trailing(query)

    found =
      if trimmed == query or finished_bites?(trimmed, todos),
        do: titles(query, todos, opts),
        else: []

    case found do
      [] -> titles(trimmed, todos, opts)
      found -> found
    end
  end

  # A query of emoji or punctuation alone has no words, and nor has a title
  # like "☕☕☕", so words could never find it (QA B-376): such a query
  # matches titles holding it as text, the whole title first, then shorter.
  defp wordless_titles(query, todos, opts) do
    if String.length(query) < @min_chars do
      []
    else
      open_first? = Keyword.get(opts, :open_first, false)

      todos
      |> Enum.filter(&String.contains?(String.downcase(&1.title || ""), String.downcase(query)))
      |> Enum.sort_by(fn todo ->
        title = String.trim(todo.title || "")
        finished? = open_first? and Map.get(todo, :status) in ["done", "cancelled"]
        {finished?, title != query, String.length(title), String.downcase(title), todo.uuid}
      end)
      |> Enum.take(Keyword.get(opts, :limit, @limit))
    end
  end

  # Whether the query's last word, read as finished, is a word some title has
  # (exactly or by one slip).
  defp finished_bites?(query, todos) do
    case words(query) do
      [] -> false
      words -> Enum.any?(todos, &matches_any?(List.last(words), false, words(&1.title)))
    end
  end

  defp drop_unfinished(words, nil, _candidates), do: words

  defp drop_unfinished(words, typing, candidates) do
    bites? =
      Enum.any?(candidates, fn {_todo, title_words} -> matches_any?(typing, true, title_words) end)

    if bites?, do: words, else: List.delete_at(words, -1)
  end

  # The longest start a title word shares with the left-out last word, from
  # two letters up: "156a" shares 3 with "156" and 2 with "150".
  defp near_start(nil, _title_words), do: 0

  defp near_start(word, title_words) do
    letters = String.graphemes(word)

    title_words
    |> Enum.map(fn title_word ->
      letters
      |> Enum.zip(String.graphemes(title_word))
      |> Enum.take_while(fn {a, b} -> a == b end)
      |> length()
    end)
    |> Enum.filter(&(&1 >= 2))
    |> Enum.max(fn -> 0 end)
  end

  # `{coverage, exact, precision}` or nil. Coverage counts the draft's
  # content words a title matches; stopwords never count, so "call the"
  # isn't a match for every "… the …" title. Exact counts those the title
  # has as whole words, so "plan" puts "Plan the cobalt expedition" before
  # "Water the plants" (QA B-284).
  defp score(draft_words, typing, title_words) do
    wanted = content(draft_words)
    real = wanted |> Enum.filter(&matches_any?(&1, &1 == typing, title_words))

    # At least 60% of the draft's real words: `real / wanted >= 3 / 5`.
    if real == [] or length(real) * 5 < length(wanted) * 3 do
      nil
    else
      coverage = length(real) / length(wanted)
      exact = Enum.count(real, &(&1 in title_words))
      precision = length(real) / max(length(content(title_words)), 1)
      {coverage, exact, precision}
    end
  end

  defp matches_any?(word, typing?, title_words) do
    Enum.any?(title_words, fn title_word ->
      title_word == word or
        (typing? and String.length(word) >= 2 and String.starts_with?(title_word, word)) or
        near?(word, title_word)
    end)
  end

  # One slip in a word long enough for it to be a slip, not a different word.
  defp near?(a, b) do
    String.length(a) >= 5 and String.length(b) >= 5 and
      abs(String.length(a) - String.length(b)) <= 1 and
      String.jaro_distance(a, b) >= 0.9
  end

  defp content(words), do: Enum.reject(words, &(&1 in @stopwords))

  defp words(nil), do: []

  defp words(text) when is_binary(text) do
    ~r/[\p{L}\p{N}]+/u
    |> Regex.scan(String.downcase(text))
    |> List.flatten()
  end

  defp words(_other), do: []
end
