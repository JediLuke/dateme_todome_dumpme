defmodule TodoMe.ConfirmTitleNoGapSpex do
  @moduledoc """
  The delete and complete confirms cut a long title after its last whole
  word: "…insurance paper…", never "…insurance paper …".

  From QA B-255 (shift 20261016-005001): both confirms cut the title to
  their 440 px line with `FontMetrics.shorten/5`, which cuts at a
  character and kept the space before the "…" (B-241's pattern, in files
  it didn't reach). The title below cuts just after "paper " there.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Renew the car registration and the insurance paper at the office"
  @child "Ring the office"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A confirm's cut title has no gap before its …",
    description: "Delete this TODO? and Complete this TODO? cut after a word, not a space",
    tags: [:confirm, :delete, :complete] do
    scenario "a long title with an open subtask, completed then deleted" do
      given_ "the long TODO, made in the New TODO dialog, has an open subtask", context do
        AppReset.reset_view!()
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(300)
        Keyboard.type(@title)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @title end)),
               "the typed TODO never reached the store"

        assert AppReset.wait_for_view(&(&1.dialog == nil)), "New TODO did not close"
        assert AppReset.wait_for_text?(@title), "the new row is not drawn"
        Process.sleep(300)
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane did not open"
        Process.sleep(300)
        AppReset.focus_field!(:subtask_field)
        Keyboard.type(@child)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @child end)),
               "the typed subtask never reached the store"

        {:ok, context}
      end

      when_ "Complete is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:complete_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "Complete did not ask (the TODO has an open subtask)"

        {:ok, context}
      end

      then_ "Complete this TODO? cuts the title after a word", context do
        assert_cut_without_gap("Complete this TODO?")
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not cancel the confirm"
        {:ok, context}
      end

      when_ "Delete is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:delete_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)),
               "Delete did not ask"

        {:ok, context}
      end

      then_ "Delete this TODO? cuts the title after a word", context do
        assert_cut_without_gap("Delete this TODO?")
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not keep the TODO"
        {:ok, context}
      end
    end
  end

  defp assert_cut_without_gap(heading) do
    assert AppReset.wait_for_text?(heading), "#{heading} is not drawn"
    Process.sleep(200)

    assert AppReset.wait_for_text_matching?(~r/^Renew the car registration and the.*…$/u),
           "the confirm's title is not drawn cut: #{inspect(texts())}"

    gapped = Enum.filter(texts(), &(&1 =~ ~r/\s…$/u))
    assert gapped == [], "cut with a gap before the …: #{inspect(gapped)}"
  end

  defp texts, do: ScenicMcp.Query.text_with_positions() |> Enum.map(& &1.text)
end
