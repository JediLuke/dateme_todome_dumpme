defmodule TodoMe.RandomSampleWhitespaceSpex do
  @moduledoc """
  A `random:N` sample is not redrawn by whitespace typed in the bar: a
  space typed and taken back leaves the same rows on screen.

  From QA B-272 (shift 20261016-073001): the store took a new seed whenever
  the bar's raw text changed, so a space and a Backspace (or a trailing
  space) drew a new sample of the same query. Four of the nine fixture
  TODOs are sampled; a redraw keeps the same four once in 126 tries, and
  this spex asks three times. Typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Random sample and whitespace",
    description: "a space typed and deleted keeps random:N's sample",
    tags: [:search] do
    scenario "random:4, then a space and a Backspace, three times" do
      given_ "a random:4 search typed into the bar", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.click_element_at!(:search_field)
        Process.sleep(400)
        Keyboard.type("random:4")

        assert AppReset.wait_for_todos(fn snap ->
                 snap.search == "random:4" and length(snap.visible) == 4
               end),
               "the bar never ran random:4: #{inspect(AppReset.todos().search)}"

        {:ok, Map.put(context, :sample, sample())}
      end

      when_ "a space is typed and then deleted, three times", context do
        samples =
          for _ <- 1..3 do
            Keyboard.type(" ")
            assert AppReset.wait_for_todos(&(&1.search == "random:4 ")), "the space was not typed"
            spaced = sample()
            Keyboard.chord(:key_backspace)
            assert AppReset.wait_for_todos(&(&1.search == "random:4")), "Backspace did not land"
            [spaced, sample()]
          end

        {:ok, Map.put(context, :samples, List.flatten(samples))}
      end

      then_ "the same four TODOs were on screen throughout", context do
        assert Enum.all?(context.samples, &(&1 == context.sample)),
               "whitespace redrew the sample: #{inspect(context.sample)} → " <>
                 inspect(Enum.uniq(context.samples))

        {:ok, context}
      end
    end
  end

  # What the screen shows, once the store has caught up: the visible uuids.
  defp sample do
    Process.sleep(200)
    AppReset.todos().visible |> Enum.map(& &1.uuid) |> MapSet.new()
  end
end
