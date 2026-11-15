defmodule TodoMe.PaneFieldCutSpex do
  @moduledoc """
  Ctrl+X in the details pane's three foot fields: "+ blocked by…",
  "↳ make subtask of…" and "+ add a subtask…".

  QA B-371: contrib answers Ctrl+X with `{:clipboard_cut, id, cut}` alone,
  never a `text_changed` (B-114), and the pane re-read the field only for
  the editor's title, description and Tags. A query cut to nothing kept its
  candidates, and Enter in the empty field linked the first of them; a
  subtask draft cut to nothing still held the pane, so a press on another
  row was refused as "editing in progress".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @linked "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp link_uuids(todos, uuid, kind) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: k, uuid: u} <- links, to_string(k) == kind, do: u

      _none ->
        []
    end
  end

  defp open_and_focus!(title, field, focus) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking the row did not open #{title}"

    assert AppReset.wait_for_on_screen?([field])
    Process.sleep(300)
    AppReset.click_element_at!(field)

    assert AppReset.wait_for_view(&(&1.focus == focus)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    # Keys within ~40 ms of the press are dropped (STATE: B-318 craft).
    Process.sleep(200)
    uuid
  end

  defp cut_all! do
    Keyboard.chord(:key_a, [:ctrl])
    Process.sleep(150)
    Keyboard.chord(:key_x, [:ctrl])
    Process.sleep(500)
  end

  spex "Ctrl+X in the details pane's foot fields",
    description: "a cut empties the pane's idea of the field, not just the field",
    tags: [:clipboard, :links, :details] do
    scenario "Enter after cutting \"+ blocked by…\" empty links nothing" do
      given_ "\"Fix the leaking tap\" is open with \"cobalt\" in \"+ blocked by…\"",
             context do
        AppReset.reset!()
        uuid = open_and_focus!("Fix the leaking tap", :blocker_pick_field, :blocker_pick)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "nothing was listed"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the query is cut with Ctrl+A, Ctrl+X and Enter is pressed", context do
        cut_all!()
        Keyboard.chord(:key_enter)
        Process.sleep(1_000)
        {:ok, context}
      end

      then_ "no link was made", context do
        links = link_uuids(AppReset.todos(), context.uuid, "blocked_by")
        assert links == [], "Enter in the emptied field linked #{inspect(links)}"
        {:ok, context}
      end
    end

    scenario "Enter after cutting \"make subtask of…\" empty moves nothing" do
      given_ "\"Water the plants\" is open with \"cobalt\" in \"make subtask of…\"",
             context do
        AppReset.reset!()
        uuid = open_and_focus!("Water the plants", :parent_pick_field, :parent_pick)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:parent_pick_0]), "nothing was listed"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the query is cut with Ctrl+A, Ctrl+X and Enter is pressed", context do
        cut_all!()
        Keyboard.chord(:key_enter)
        Process.sleep(1_000)
        {:ok, context}
      end

      then_ "the TODO is not made a subtask", context do
        parents = link_uuids(AppReset.todos(), context.uuid, "subtask_of")

        assert parents == [],
               "Enter in the emptied field made it a subtask of #{inspect(parents)}"

        {:ok, context}
      end
    end

    scenario "a subtask draft cut to nothing no longer holds the pane" do
      given_ "\"#{@linked}\" is open with \"charter\" in \"+ add a subtask…\"", context do
        AppReset.reset!()
        open_and_focus!(@linked, :subtask_field, :subtask)
        Keyboard.type("charter")
        assert AppReset.wait_for_view(& &1.pane_unsaved?), "the draft never held the pane"
        {:ok, context}
      end

      when_ "the draft is cut with Ctrl+A, Ctrl+X and another row is pressed", context do
        cut_all!()
        other = AppReset.todo!("Water the plants")
        AppReset.click_todo!(other.title)
        {:ok, Map.put(context, :other, other)}
      end

      then_ "the other TODO opens", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.other.uuid)),
               "the press was refused: #{inspect(AppReset.view().status_message)}"

        {:ok, context}
      end
    end
  end
end
