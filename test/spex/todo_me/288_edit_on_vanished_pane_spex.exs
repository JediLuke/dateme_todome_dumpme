defmodule TodoMe.EditOnVanishedPaneSpex do
  @moduledoc """
  Edit, from the TODO menu or with `e`, while the details pane says "This
  TODO is no longer here" does nothing: there is nothing left to edit, and
  the keyboard keeps working.

  From QA B-399 (shift 20261018-102001): both routes put the view into
  editing with no editor drawn, so every shortcut (`n`, `/`, `j`…) was
  swallowed as typing until Esc, and nothing on screen said why.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @gone "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Edit on a pane whose TODO another client deleted",
    description: "does nothing, and the shortcuts still work",
    tags: [:edit, :memex, :menubar, :keyboard] do
    scenario "the TODO menu's Edit TODO" do
      given_ "\"#{@gone}\" open, Edit TODO seen to work on it, then deleted by another client",
             context do
        # A positive control (QA B-412): the same two presses must start
        # editing while the TODO is still here, or a menu that never opened
        # would pass the `refute` below.
        open_then_vanish!(fn ->
          menu_edit_todo!()

          assert AppReset.wait_for_view(& &1.editing?, 1_500),
                 "control: Edit TODO in the TODO menu did not edit a TODO that is here"

          Keyboard.chord(:key_esc)
          assert AppReset.wait_for_view(&(not &1.editing?)), "control: Esc left the editor open"
        end)

        {:ok, context}
      end

      when_ "Edit TODO is clicked in the TODO menu", context do
        menu_edit_todo!()
        {:ok, context}
      end

      then_ "the view is not editing, and n opens the New TODO dialog", context do
        refute AppReset.wait_for_view(& &1.editing?, 1_000),
               "Edit TODO started editing a TODO that is gone (view: " <>
                 "#{inspect(Map.take(ViewStore.sync(), [:editing?, :focus]))})"

        Keyboard.type("n")

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo), 1_500),
               "n was swallowed after Edit TODO (view: " <>
                 "#{inspect(Map.take(ViewStore.sync(), [:editing?, :focus, :dialog]))})"

        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "e, then n" do
      given_ "\"#{@gone}\" open, then deleted by another client", context do
        open_then_vanish!()
        {:ok, context}
      end

      when_ "e is pressed, then n", context do
        Process.sleep(300)
        Keyboard.type("e")
        Process.sleep(300)
        Keyboard.type("n")
        {:ok, context}
      end

      then_ "e started nothing, and n opens the New TODO dialog", context do
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo), 1_500),
               "n was swallowed after e (view: " <>
                 "#{inspect(Map.take(ViewStore.sync(), [:editing?, :focus, :dialog]))})"

        refute ViewStore.sync().editing?, "e started editing a TODO that is gone"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  defp open_then_vanish!(while_here \\ fn -> :ok end) do
    AppReset.reset!()
    uuid = AppReset.todo!(@gone).uuid
    AppReset.click_todo!(@gone)
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
    while_here.()
    # Setup, not the gesture under test: another client's delete.
    MemexSeeder.delete_prefixed_as_another_client!(@gone)
    assert AppReset.wait_for_text?("This TODO is no longer here")
  end

  defp menu_edit_todo! do
    Probes.click_element("icon_menu_todo")
    Process.sleep(400)
    %{left: x, top: y, width: w, height: h} = row_bounds!("icon_menu_todo_menu_edit_todo")
    Probes.click(x + w / 2, y + h / 2)
    Process.sleep(300)
  end

  defp row_bounds!(row_id, tries \\ 10) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    found =
      Enum.find_value(elements, fn element ->
        id = Map.get(element, "raw_id") || Map.get(element, :raw_id)
        if to_string(id) == row_id, do: Map.get(element, "bounds") || Map.get(element, :bounds)
      end)

    cond do
      found ->
        Map.new(~w(left top width height)a, fn key ->
          {key, round(Map.get(found, to_string(key)) || Map.get(found, key))}
        end)

      tries > 0 ->
        Process.sleep(150)
        row_bounds!(row_id, tries - 1)

      true ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
    end
  end
end
