defmodule TodoMe.ParentPickHintSpex do
  @moduledoc """
  The status bar's hint follows the pane field that has the keyboard.
  "↳ make subtask of…" showed New subtask…'s "enter add    esc back", but
  its Enter moves the open TODO under the first TODO listed and its Esc
  empties it (QA B-196). Pressing from one field to the other must leave
  the keyboard with the field pressed.

  Typed with real key presses; the TODO and the fields are pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @open "Old idea"
  @pick_hint ~r/^enter move under first\s+esc clear$/
  @subtask_hint ~r/^enter add\s+esc back$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_in_pane!(title) do
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(title)} did not open it in the pane"

    assert AppReset.wait_for_on_screen?([:parent_pick_field])
    Process.sleep(300)
  end

  spex "make subtask of… has a hint of its own",
    description: "the status bar names that field's Enter and Esc, not New subtask…'s",
    tags: [:subtasks, :details, :status_bar] do
    scenario "typing in make subtask of… shows its keys, and Esc gives the list back" do
      given_ "a TODO is open in the pane", context do
        open_in_pane!(@open)
        {:ok, context}
      end

      when_ "make subtask of… is pressed and a query typed", context do
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("plan")
        {:ok, context}
      end

      then_ "the status bar names Enter's move and Esc's clear", context do
        assert AppReset.wait_for_text_matching?(@pick_hint),
               "the status bar does not show make subtask of…'s keys"

        refute AppReset.wait_for_text_matching?(@subtask_hint, 300),
               "the status bar shows New subtask…'s hint over make subtask of…"

        {:ok, context}
      end

      and_ "Esc empties the field and gives the keyboard to the list", context do
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(&(&1.focus == :list)),
               "Esc left the keyboard in make subtask of…"

        refute AppReset.wait_for_text_matching?(@pick_hint, 300),
               "the hint outlived the field's focus"

        refute AppReset.wait_for_text_matching?(~r/^plan$/, 300),
               "Esc did not empty make subtask of…"

        {:ok, context}
      end
    end

    scenario "pressing New subtask… from make subtask of… moves the keyboard and the hint" do
      given_ "make subtask of… has the keyboard", context do
        open_in_pane!(@open)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        Keyboard.type("pl")
        assert AppReset.wait_for_text_matching?(@pick_hint)
        {:ok, context}
      end

      when_ "New subtask… is pressed and a title typed", context do
        AppReset.click_element_at!(:subtask_field)
        Process.sleep(400)
        Keyboard.type("jk")
        {:ok, context}
      end

      then_ "the subtask field has the keyboard and its own hint", context do
        assert AppReset.wait_for_view(&(&1.focus == :subtask)),
               "the keyboard is not with New subtask…: #{inspect(AppReset.view().focus)}"

        assert AppReset.wait_for_text_matching?(@subtask_hint),
               "the status bar does not show New subtask…'s keys"

        assert AppReset.wait_for_text_matching?(~r/^jk$/),
               "the letters typed did not land in New subtask…"

        {:ok, context}
      end
    end
  end
end
