defmodule TodoMe.RandomSampleSpex do
  @moduledoc """
  A random sample is drawn once and stays put while you work through it.

  From QA B-064 (shift 20261013-154001): every recompute re-ran
  `Enum.take_random/2`, so ticking off one TODO of a `random:N` search (or of
  the "Random 20" preset, which types the same query) drew a fresh sample and
  swapped the other rows out from under the user.

  Four of the nine fixture TODOs are sampled; two completions in a row that
  each redrew would keep the same four only once in about 16,000 runs.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Random sample", description: "random:N survives writes", tags: [:search] do
    scenario "completing a sampled TODO leaves the sample alone" do
      given_ "a random:4 search typed into the bar", context do
        AppReset.reset!()
        AppReset.reset_view!()

        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("random:4")
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_todos(fn snap ->
                 snap.search == "random:4" and length(snap.visible) == 4
               end),
               "the bar never ran random:4: #{inspect(AppReset.todos().search)}"

        {:ok, Map.put(context, :sample, sample())}
      end

      when_ "the TODO under the cursor is completed with space, twice", context do
        # QA B-077: this space sometimes completes nothing in a full run.
        # Where focus and the bar stood around the `j` says which race it is.
        # `published/0` reads without waiting, so it can't hide the race.
        before_j = published()
        Keyboard.type("j")
        assert AppReset.wait_for_todos(fn snap -> snap.cursor != nil end)
        cursor = AppReset.todos().cursor
        before_space = published()
        # The fixture's "Shipped it" is already done, and the sample can put
        # the cursor on it; space then reopens it. Expect the toggle either
        # way: a space that does nothing still fails (QA B-077).
        was = status_of(cursor)

        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn _ -> status_of(cursor) != was end),
               "space did not toggle #{inspect(cursor)} (status #{inspect(was)}); " <>
                 "{focus, search, dialog} before j: #{inspect(before_j)}, before space: " <>
                 "#{inspect(before_space)}, now: #{inspect(published())}"

        toggled = status_of(cursor)

        # A redraw here also moves the cursor off the completed TODO, so the
        # second space would land elsewhere: catch it before that.
        assert sample() == context.sample,
               "the first completion redrew the sample: #{inspect(context.sample)} → #{inspect(sample())}"

        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn _ -> status_of(cursor) != toggled end),
               "the second space did not toggle the TODO under the cursor back"

        {:ok, context}
      end

      then_ "the same four TODOs are still the ones on screen", context do
        assert sample() == context.sample,
               "the second completion redrew the sample: #{inspect(context.sample)} → #{inspect(sample())}"

        {:ok, context}
      end
    end
  end

  # What the screen shows: the published snapshot, as a set of uuids.
  defp sample do
    Process.sleep(200)
    %{visible: visible} = Scenic.PubSub.get(:radix_todos)
    visible |> Enum.map(& &1.uuid) |> MapSet.new()
  end

  # {focus, search, dialog} as last published, for B-077's failure message only.
  defp published do
    view = Scenic.PubSub.get(:radix_todo_view)
    {view.focus, Scenic.PubSub.get(:radix_todos).search, Map.get(view, :dialog)}
  end

  defp status_of(uuid) do
    %{all: all} = Scenic.PubSub.get(:radix_todos)
    Enum.find_value(all, &(&1.uuid == uuid && &1.status))
  end
end
