defmodule TodoMe.IndentedParagraphClickSpex do
  @moduledoc """
  A press at the start of the second drawn row of an indented paragraph
  puts the caret before that row's first word, so a letter typed there
  lands in front of it.

  From QA B-455 (shift 20261019-070001, C-02): contrib's word wrap swallowed
  a paragraph's leading spaces, so the first drawn row lost its indent while
  the caret and press mapping counted from 0 as if it were still there.
  Every row after it was taken to start the indent plus one character too
  early: a press before "w20" typed "wZ20", and before a link's ")" put the
  letter inside its uuid. Upstream (`qa/patches/b455_wrap_indent.patch`):
  parked in `qa/patches/` until the contrib bump.

  Typed with real key presses; the row is pressed with the mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  # Two spaces of indent, then numbered words, long enough to wrap twice in
  # the editor at any window width the spex run at.
  @paragraph "  " <> Enum.map_join(1..60, " ", &"w#{String.pad_leading(to_string(&1), 2, "0")}")

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_origin!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "A press on an indented paragraph's second row",
    description: "the caret goes before the row's first word, not inside the row above",
    tags: [:edit, :mouse, :wrap] do
    scenario "press at the start of drawn row 2, type Z, Ctrl+S" do
      given_ "the editor holds an indented paragraph that wraps", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(300)
        Keyboard.chord(:key_a, [:ctrl])
        Process.sleep(200)
        Keyboard.type(@paragraph)
        Process.sleep(500)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "row 2 is pressed in the field's left padding and Z typed", context do
        # The field's origin; its text is padded 10 px, and drawn rows are
        # 16 px apart from 4 px down, so (4, 27) is row 2, left of its text.
        {x, y} = screen_origin!(:description_editor)
        Probes.click(x + 4, y + 27)
        Process.sleep(300)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "Z is stored in front of a word, and the indent is kept", context do
        saved? =
          AppReset.wait_for_todos(fn _todos ->
            data = stored(context.uuid).data
            data != "no priority, needs triage" and String.contains?(data, "Z")
          end)

        data = stored(context.uuid).data
        if not saved?, do: flunk("the edit was not saved: #{inspect(data)}")

        if not Regex.match?(~r/^  w01 .* Zw\d\d /, data) do
          flunk("Z did not land before row 2's first word: #{inspect(data)}")
        end

        {:ok, context}
      end
    end
  end
end
