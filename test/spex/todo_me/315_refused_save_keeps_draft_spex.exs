defmodule TodoMe.RefusedSaveKeepsDraftSpex do
  @moduledoc """
  A Save the memex refuses leaves the editor open with the draft, and the
  same Save stores it once the memex is free.

  From QA B-436 (shift 20261019-005001, P2-01 pass 3): with another program
  holding the memex's write lock, Ctrl+S (or the Save button) in the details
  editor closed the editor at once, before the write had been tried. The
  write then failed with "Database busy", and the viewer came back with the
  old title: the typed edit was gone, with no way back.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  # `@title` in the editor with `suffix` typed after it, then the memex
  # held by another program.
  defp edited_under_lock!(suffix) do
    AppReset.reset!()
    assert AppReset.wait_for_text?(@title)
    Process.sleep(300)
    AppReset.click_todo!(@title)
    uuid = AppReset.todo!(@title).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row did not open"
    Process.sleep(600)
    Keyboard.type("e")
    assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
    Process.sleep(400)
    Keyboard.chord(:key_end)
    Keyboard.type(suffix)
    assert AppReset.wait_for_text_matching?(~r/#{suffix}$/), "the title never drew the text"
    Process.sleep(300)
    release = MemexSeeder.hold_write_lock_as_another_client!()
    %{uuid: uuid, release: release, typed: @title <> suffix}
  end

  # The refusal reached the store, and the pane has had a moment with it.
  defp refused!(context) do
    if not AppReset.wait_for_todos(&is_binary(&1.last_error), 8_000) do
      context.release.()
      flunk("the refused Save was never reported")
    end

    Process.sleep(500)
  end

  defp still_editing!(context) do
    editing? = AppReset.view().editing?
    drawn? = AppReset.wait_for_text_matching?(~r/^#{context.typed}$/)
    title = stored(context.uuid).title
    context.release.()

    if not editing? or not drawn? or title != @title do
      flunk("editing? #{editing?}, draft drawn? #{drawn?}, stored title #{inspect(title)}")
    end
  end

  defp saved_once_free!(context) do
    assert AppReset.wait_for_todos(fn snap ->
             is_nil(snap.last_error) and
               Enum.any?(snap.all, &(&1.uuid == context.uuid and &1.title == context.typed))
           end),
           "after the lock: stored #{inspect(stored(context.uuid).title)}"

    assert AppReset.wait_for_view(&(not &1.editing?)), "the landed Save left the editor open"
  end

  spex "A Save the memex refuses",
    description: "keeps the editor and its draft, and the next Save stores it",
    tags: [:edit, :details, :memex, :persistence, :validation] do
    scenario "Ctrl+S while another program holds the memex" do
      given_ "#{@title} in the editor with \" busy-save\" typed, the memex held", context do
        {:ok, Map.merge(context, edited_under_lock!(" busy-save"))}
      end

      when_ "Ctrl+S is pressed and the memex refuses it", context do
        Keyboard.chord(:key_s, [:ctrl])
        refused!(context)
        {:ok, context}
      end

      then_ "the editor is still open with the draft, and nothing was stored", context do
        still_editing!(context)
        {:ok, context}
      end

      then_ "once the lock goes, Ctrl+S stores the edit and closes the editor", context do
        Keyboard.chord(:key_s, [:ctrl])
        saved_once_free!(context)
        {:ok, context}
      end
    end

    scenario "the Save button while another program holds the memex" do
      given_ "#{@title} in the editor with \" busy-click\" typed, the memex held", context do
        {:ok, Map.merge(context, edited_under_lock!(" busy-click"))}
      end

      when_ "Save is pressed and the memex refuses it", context do
        {sx, sy} = screen_point!(:save_todo)
        Probes.click(sx, sy)
        refused!(context)
        {:ok, Map.put(context, :save, {sx, sy})}
      end

      then_ "the editor is still open with the draft, and nothing was stored", context do
        still_editing!(context)
        {:ok, context}
      end

      then_ "once the lock goes, Save stores the edit and closes the editor", context do
        {sx, sy} = context.save
        Probes.click(sx, sy)
        saved_once_free!(context)
        {:ok, context}
      end
    end
  end
end
