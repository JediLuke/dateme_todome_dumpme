defmodule TodoMe.BandLitLabelKeptSpex do
  @moduledoc """
  QA B-389: the Tags band's Down highlight was kept as a row number and
  looked up again in the live label vocabulary. When another memex client
  added a label sorting above the lit one, the band still drew the old
  rows, but Enter took the row's new occupant: a label the user never saw.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Spex 277 lit label"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    MemexSeeder.write_as_another_client!("Old idea", "spex 277", ["zz-one"])
    MemexSeeder.write_as_another_client!("Read Widgex guide", "spex 277", ["zz-a"])
    :ok
  end

  spex "Enter in Tags takes the label the band lit",
    description: "zz-a lit with Down; zz-0 added elsewhere; Enter still adds zz-a",
    tags: [:create, :tags, :qa] do
    scenario "another client adds a label above the lit one" do
      given_ "the New TODO dialog with zz typed in Tags and zz-a lit", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        Process.sleep(200)
        Keyboard.type(@title)
        AppReset.focus_field!(:tag_field)
        Process.sleep(300)
        Keyboard.type("zz")
        assert AppReset.wait_for_text?("zz-one"), "the band never offered zz-one"

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        {:ok, context}
      end

      when_ "another client adds zz-0, then Enter and Create", context do
        MemexSeeder.write_as_another_client!("Water the plants", "spex 277", ["zz-0"])
        Process.sleep(500)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries zz-a, the lit label, and not zz-0", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "Create made no #{inspect(@title)}"

        created = Enum.find(AppReset.todos().all, &(&1.title == @title))

        assert "zz-a" in created.tags and "zz-0" not in created.tags,
               "Enter took a label the band never lit: #{inspect(created.tags)}"

        {:ok, context}
      end
    end
  end
end
