defmodule TodoMe.DialogDraftParkingSpex do
  @moduledoc """
  QA B-026, Q-006's answer: "Esc and a click outside close the dialog but
  park the draft, and the next `n` or New TODO restores it. Cancel and
  Create clear it."

  The draft is component-local, so the spex proves it the only black-box
  way: by finally pressing Create and reading what was written.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp open_dialog! do
    Keyboard.type("n")

    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
           "n did not open the New TODO dialog"

    Process.sleep(500)
  end

  defp assert_closed!(how) do
    assert AppReset.wait_for_view(fn view -> view.dialog == nil end),
           "#{how} did not close the dialog"

    Process.sleep(300)
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "The New TODO dialog parks its draft",
    description: "Esc and a click outside keep the draft; Cancel and Create clear it",
    tags: [:dialog, :draft] do
    scenario "a draft survives Esc and a click outside, and Create writes it" do
      given_ "a title, a tag and a half-typed tag in the dialog", context do
        AppReset.reset_view!()
        open_dialog!()
        Keyboard.type("Parked draft")
        # Tab ring: title → description → tags (B-024).
        Keyboard.chord(:key_tab)
        Keyboard.type("first line")
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        Keyboard.type("home")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("half")
        Process.sleep(300)
        {:ok, context}
      end

      when_ "Esc closes it, n reopens it, a click outside closes it, n again", context do
        # The half-typed tag is no label yet, so the band under Tags offers
        # it as new (T-101): the first Esc hides the band, as with any open
        # list (B-139), and the dialog stays.
        assert AppReset.wait_for_text?("+ new tag #half"), "the band offers no new tag"
        Keyboard.chord(:key_esc)
        Process.sleep(300)

        assert AppReset.view().dialog == :new_todo,
               "the first Esc closed the dialog, not the band"

        Keyboard.chord(:key_esc)
        assert_closed!("Esc")
        open_dialog!()
        # Far left, low: the scrim, well clear of the panel.
        Probes.click(40, 900)
        assert_closed!("a click outside the panel")
        open_dialog!()
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "Create writes the whole parked draft", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 case created("Parked draft") do
                   nil ->
                     false

                   todo ->
                     todo.data == "first line" and "home" in todo.tags and "half" in todo.tags
                 end
               end),
               "the parked draft did not come back whole: " <>
                 inspect(created("Parked draft") || Enum.map(AppReset.todos().all, & &1.title))

        {:ok, context}
      end

      then_ "Create cleared it: the next dialog starts empty", context do
        assert_closed!("Create")
        open_dialog!()
        Keyboard.type("After create")
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn _todos -> created("After create") != nil end),
               "a fresh title after Create did not make \"After create\": " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        assert created("After create").tags |> Enum.reject(&(&1 == "#TODO")) == [],
               "Create left tags behind: #{inspect(created("After create").tags)}"

        {:ok, context}
      end
    end

    scenario "Cancel throws the draft away" do
      given_ "a typed title, then Cancel", context do
        AppReset.reset_view!()
        open_dialog!()
        Keyboard.type("Thrown away")
        Process.sleep(200)
        Probes.click_element("cancel_todo")
        assert_closed!("Cancel")
        {:ok, context}
      end

      then_ "the next dialog starts empty", context do
        open_dialog!()
        Keyboard.type("Fresh start")
        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn _todos -> created("Fresh start") != nil end),
               "Cancel did not clear the draft: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        MemexSeeder.reset!()
        {:ok, context}
      end
    end
  end
end
