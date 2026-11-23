defmodule TodoMe.TagOrderSpex do
  @moduledoc """
  The tag suggestions sort like titles: case-insensitive, an accented letter
  with its plain one, the exact spelling breaking a tie.

  From QA Q-043 (B-227's leftover, answered 2026-10-15): the lists sorted by
  raw codepoint, so every capitalised label came before every lower-case one
  ("Work" before "errands") and "été" after "zoo".
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Tag order", description: "suggestions sort like titles", tags: [:tags] do
    scenario "the first suggestion for a fragment is the first by the title sort" do
      given_ "labels \"Work\", \"errands\" and \"work\" on the fixture", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.create_todo(%{title: "Order zoo", tags: ["zoo", "Work"]})
        TodoStore.create_todo(%{title: "Order errands", tags: ["errands", "été"]})
        TodoStore.create_todo(%{title: "Order work", tags: ["work"]})

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.count(snap.all, &String.starts_with?(&1.title, "Order ")) == 3
               end),
               "the labelled TODOs never reached the store"

        {:ok, context}
      end

      when_ "New TODO's Tags field gets \"r\", then Down and Enter", context do
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Keyboard.type("Order probe")
        assert AppReset.wait_for_on_screen?([:tag_field]), "the dialog never unparked"
        AppReset.click_element_at!(:tag_field)
        Process.sleep(300)

        # "r" is in "errands", "Work" and "work": by codepoint "Work" led.
        Keyboard.type("r")
        Process.sleep(300)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries \"errands\", the first by the title sort", context do
        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.title == "Order probe"))
               end),
               "Create made no \"Order probe\""

        probe = Enum.find(AppReset.todos().all, &(&1.title == "Order probe"))

        assert "errands" in probe.tags and "Work" not in probe.tags,
               "the first suggestion for \"r\" was not \"errands\": tags #{inspect(probe.tags)}"

        {:ok, context}
      end
    end
  end
end
