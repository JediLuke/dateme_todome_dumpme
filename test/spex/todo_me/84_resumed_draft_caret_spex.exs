defmodule TodoMe.ResumedDraftCaretSpex do
  @moduledoc """
  QA B-149 (shift 20261014-140001): reopening the New TODO dialog on a parked
  draft left the title field with no caret. Typing still landed, but nothing
  showed where it would go.

  Each reopen on a changed draft re-ran the field's `init` in place, which
  starts another 500 ms blink timer without stopping the last; two timers a
  few ms apart toggle the caret straight back. The spex reads what is drawn,
  the field's own draw script, and never clicks it: a click resets the caret
  and would hide the bug.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp open_dialog! do
    Keyboard.type("n")

    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
           "n did not open the New TODO dialog"

    Process.sleep(600)
  end

  # The caret's toggles over `ms`, read from the title field's own draw
  # script (the caret is its 2-px filled rect), sampled every few ms. One
  # 500 ms blink timer toggles it every 500 ms; any second timer puts two
  # toggles within 250 ms of each other, or so close that it never shows.
  defp caret_toggles(ms) do
    {:ok, %Scenic.ViewPort{script_table: table}} = Scenic.ViewPort.info(:main_viewport)
    deadline = System.monotonic_time(:millisecond) + ms

    Stream.repeatedly(fn ->
      Process.sleep(2)
      {System.monotonic_time(:millisecond), caret_drawn?(table)}
    end)
    |> Enum.take_while(fn {t, _} -> t <= deadline end)
    |> Enum.chunk_by(fn {_t, drawn?} -> drawn? end)
    |> Enum.map(fn [{t, drawn?} | _] -> {t, drawn?} end)
  end

  defp caret_drawn?(table) do
    case :ets.lookup(table, "title_field") do
      [entry | _] ->
        entry
        |> elem(1)
        |> Enum.any?(&match?({:draw_rect, {2, _h, :fill}}, &1))

      [] ->
        flunk("the dialog's title field has no draw script")
    end
  end

  defp assert_steady_blink!(what) do
    runs = caret_toggles(2_600)
    gaps = runs |> Enum.map(&elem(&1, 0)) |> Enum.chunk_every(2, 1, :discard)

    assert Enum.any?(runs, &elem(&1, 1)), "#{what}: the caret was never drawn"

    assert length(runs) >= 4,
           "#{what}: the caret stopped blinking (#{length(runs)} states in 2.6 s)"

    # One short gap is an event resetting the caret (an open, a keystroke);
    # a second timer repeats its short gap every 500 ms.
    short = for [a, b] <- gaps, b - a < 400, do: b - a

    assert length(short) <= 1,
           "#{what}: the caret toggled after #{inspect(short)} ms, not every 500 ms " <>
             "(more than one blink timer)"
  end

  spex "A resumed draft shows its caret",
    description: "Reopening the dialog on a parked draft keeps the title's caret blinking",
    tags: [:dialog, :draft, :caret] do
    scenario "n, a title, Esc, n again: the caret blinks in the title" do
      given_ "a title typed into a fresh dialog, then parked with Esc", context do
        AppReset.reset_view!()
        open_dialog!()
        assert_steady_blink!("a fresh dialog")
        Keyboard.type("Caret after parking")
        Process.sleep(300)
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(fn view -> view.dialog == nil end),
               "Esc did not close the dialog"

        Process.sleep(300)
        {:ok, context}
      end

      when_ "n reopens it on the parked draft", context do
        open_dialog!()
        {:ok, context}
      end

      then_ "the title's caret blinks steadily, once every 500 ms", context do
        assert_steady_blink!("the resumed draft")

        Keyboard.chord(:key_esc)
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
