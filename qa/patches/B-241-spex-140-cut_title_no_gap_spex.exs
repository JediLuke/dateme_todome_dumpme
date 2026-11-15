defmodule TodoMe.CutTitleNoGapSpex do
  @moduledoc """
  A title cut to fit ends in "…" straight after its last whole word, never
  in a space and then "…": "Renew the car registration and…", not
  "Renew the car registration and …".

  From QA B-241 (shift 20261015-192001): `FontMetrics.shorten/5` cuts at a
  character, so a cut just after a space kept the space, a gap that reads
  as a missing word. The card (list rows, board cards) was fixed with a
  unit test; this drives the details pane's Subtasks strip, which cuts
  every subtask title to a fixed 232 px, so the title below always cuts
  just after "and ".

  PARKED by shift 20261015-192001 (written while the full spex run held the
  display, never run). To land it: move it to
  `test/spex/todo_me/140_cut_title_no_gap_spex.exs`, run it and see it red
  on "Renew the car registration and …", then
  `patch -p1 < qa/patches/B-241-details-pane.diff` (compiles clean; it
  adds `close_gap/2` to `todo_details_pane.ex` and calls it from
  `shortened/4`, the `↳ parent` label, `heading/3`, `subtask_title/1` and
  `timeline_line/2`, as `TodoCard.shorten/3` does), and see it green.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @child "Renew the car registration and the insurance papers today"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A cut title has no gap before its …",
    description: "the Subtasks strip cuts a long subtask title after a word, not a space",
    tags: [:details, :subtasks] do
    scenario "a long subtask typed into the pane" do
      given_ "the parent's details pane is open", context do
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid)),
               "clicking the parent's row did not open it"

        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "a subtask wider than the strip is typed and Entered", context do
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(300)
        AppReset.focus_field!(:subtask_field)
        Keyboard.type(@child)
        Process.sleep(300)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @child end)),
               "the typed subtask never reached the store"

        {:ok, context}
      end

      then_ "the strip shows it cut after a word, with no space before the …", context do
        assert AppReset.wait_for_text_matching?(~r/^Renew the car registration and.*…$/u),
               "the subtask row is not drawn cut: #{inspect(texts())}"

        gapped = Enum.filter(texts(), &(&1 =~ ~r/\s…$/u))
        assert gapped == [], "cut with a gap before the …: #{inspect(gapped)}"
        {:ok, context}
      end
    end
  end

  defp texts, do: ScenicMcp.Query.text_with_positions() |> Enum.map(& &1.text)
end
