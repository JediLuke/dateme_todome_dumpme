defmodule TodoMe.RefusalClearsOnMoveSpex do
  @moduledoc """
  A refused pick ("! Would make a loop: …") speaks about the TODO it was
  made on. Once another TODO opens, or the pane shuts, the user has moved on:
  the refusal goes and the status bar's hints come back. A refused Save
  speaks about the edit: Esc or Cancel drops both.

  From QA B-283: the red line stayed over another TODO's pane, and over its
  delete confirm, until the next successful write. B-293: the same for a
  refused blank title once Esc or Cancel had thrown the edit away. B-294:
  a refusal still up must not hide a newer line, or the click it refuses
  looks dead.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Fix the leaking tap"
  @blocker "Plan the cobalt expedition"
  @other "Water the plants"
  @editing "Pay the electricity bill"
  @refused "Unable to switch TODO: editing in progress"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  # `@waiting` waits on `@blocker`; `@blocker` is opened and `@waiting` picked
  # in its "+ blocked by…" field, which would close a loop.
  defp refuse_a_pick! do
    AppReset.reset!()
    waiting = AppReset.todo!(@waiting)
    blocker = AppReset.todo!(@blocker)
    # Setup, not the gesture under test.
    TodoStore.add_blocker(waiting.uuid, blocker.uuid)

    assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
           "the setup link was never stored"

    assert AppReset.wait_for_text?(@blocker)
    Process.sleep(300)
    AppReset.click_todo!(@blocker)
    assert AppReset.wait_for_view(&(&1.selected_uuid == blocker.uuid))
    assert AppReset.wait_for_on_screen?([:blocker_pick_field])
    Process.sleep(300)
    AppReset.click_element_at!(:blocker_pick_field)
    assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
    Process.sleep(300)
    Keyboard.type("leaking")
    assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
    Process.sleep(300)
    AppReset.click_element_at!(:blocker_pick_0)

    assert AppReset.wait_for_todos(&(is_binary(&1.last_error) and &1.last_error =~ "loop")),
           "the pick was not refused: #{inspect(AppReset.todos().last_error)}"

    # The refusal is not cleared by the press that made it, and is left up
    # long enough to read: the store keeps an error younger than a second
    # through a move, so a failed delete that shuts the pane still shows.
    Process.sleep(1_200)
    assert AppReset.todos().last_error =~ "loop"
  end

  # "Pay the electricity bill" in the editor, its title emptied and saved:
  # refused, the editor stays open (QA B-031).
  defp refuse_a_blank_title! do
    AppReset.reset!()
    assert AppReset.wait_for_text?(@editing)
    Process.sleep(300)
    AppReset.click_todo!(@editing)
    editing = AppReset.todo!(@editing)
    assert AppReset.wait_for_view(&(&1.selected_uuid == editing.uuid))
    Process.sleep(500)
    Keyboard.chord(:key_e)
    assert AppReset.wait_for_view(& &1.editing?)
    Process.sleep(500)
    Keyboard.chord(:key_a, [:ctrl])
    Keyboard.chord(:key_backspace)
    Process.sleep(300)
    Keyboard.chord(:key_s, [:ctrl])

    assert AppReset.wait_for_todos(&(is_binary(&1.last_error) and &1.last_error =~ "blank")),
           "the blank title was not refused: #{inspect(AppReset.todos().last_error)}"

    assert AppReset.view().editing?, "the refused Save closed the editor"
  end

  # The status bar's right-hand line, for a failure message.
  defp bar_line do
    Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^(! |Unable)/))
  end

  spex "A refusal clears when you move on",
    description: "a refused pick's red line goes once another TODO opens or the pane shuts",
    tags: [:links, :details, :status_bar] do
    scenario "opening another TODO clears the refusal" do
      given_ "a pick in \"#{@blocker}\"'s field was refused", context do
        refuse_a_pick!()
        {:ok, context}
      end

      when_ "\"#{@other}\"'s row is pressed", context do
        AppReset.click_todo!(@other)
        other = AppReset.todo!(@other)
        assert AppReset.wait_for_view(&(&1.selected_uuid == other.uuid))
        {:ok, context}
      end

      then_ "the refusal is gone", context do
        assert AppReset.wait_for_todos(&is_nil(&1.last_error)),
               "still showing: #{inspect(AppReset.todos().last_error)}"

        {:ok, context}
      end
    end

    scenario "shutting the pane clears the refusal" do
      given_ "a pick in \"#{@blocker}\"'s field was refused", context do
        refuse_a_pick!()
        {:ok, context}
      end

      when_ "the pane's × is pressed", context do
        AppReset.click_element_at!(:close_details)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid))
        {:ok, context}
      end

      then_ "the refusal is gone", context do
        assert AppReset.wait_for_todos(&is_nil(&1.last_error)),
               "still showing: #{inspect(AppReset.todos().last_error)}"

        {:ok, context}
      end
    end

    scenario "Esc out of the editor clears its blank-title refusal (B-293)" do
      given_ "a blank-title Save was refused", context do
        refuse_a_blank_title!()
        {:ok, context}
      end

      when_ "Esc cancels the edit", context do
        Keyboard.chord(:key_esc)
        # The blanked title is a changed draft: Esc asks first (M-432).
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_discard_edit))
        Process.sleep(400)
        AppReset.click_element_at!(:confirm_discard_discard)
        assert AppReset.wait_for_view(&(not &1.editing?))
        {:ok, context}
      end

      then_ "the refusal is gone and the title is untouched", context do
        assert AppReset.wait_for_todos(&is_nil(&1.last_error)),
               "still showing: #{inspect(AppReset.todos().last_error)}"

        assert AppReset.todo!(@editing)
        {:ok, context}
      end
    end

    scenario "the editor's Cancel clears its blank-title refusal (B-293)" do
      given_ "a blank-title Save was refused", context do
        refuse_a_blank_title!()
        {:ok, context}
      end

      when_ "Cancel is pressed", context do
        AppReset.click_element_at!(:cancel_edit)
        # The blanked title is a changed draft: Cancel asks first (M-432).
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_discard_edit))
        Process.sleep(400)
        AppReset.click_element_at!(:confirm_discard_discard)
        assert AppReset.wait_for_view(&(not &1.editing?))
        {:ok, context}
      end

      then_ "the refusal is gone", context do
        assert AppReset.wait_for_todos(&is_nil(&1.last_error)),
               "still showing: #{inspect(AppReset.todos().last_error)}"

        {:ok, context}
      end
    end

    scenario "a refused switch says so over a refused Save (B-294)" do
      given_ "a blank-title Save was refused, a second ago", context do
        refuse_a_blank_title!()
        assert AppReset.wait_for_text_matching?(~r/^! Title can't be blank/)
        Process.sleep(1_200)
        {:ok, Map.put(context, :editing, AppReset.todo!(@editing))}
      end

      when_ "\"#{@other}\"'s row is pressed", context do
        AppReset.click_todo!(@other)
        {:ok, context}
      end

      then_ "the switch is refused, and the line says why", context do
        assert AppReset.wait_for_text_matching?(~r/^#{@refused}/),
               "the line still says #{inspect(bar_line())}"

        view = AppReset.view()
        assert view.selected_uuid == context.editing.uuid and view.editing?
        {:ok, context}
      end

      and_ "the refused Save's line comes back when that one goes", context do
        assert AppReset.wait_for_text_matching?(~r/^! Title can't be blank/, 6_000),
               "the line says #{inspect(bar_line())}"

        assert AppReset.todos().last_error =~ "blank"
        {:ok, context}
      end
    end
  end
end
