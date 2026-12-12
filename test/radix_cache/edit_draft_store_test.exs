defmodule TodoMe.RadixCache.EditDraftStoreTest do
  @moduledoc """
  The unsaved Edit drafts outlive the store (Merlinex M-662, F-546): a
  carry put is in the file after the timer, a store started again reads it
  back, and a drop leaves the file at once. Uses a file of its own.
  """
  use ExUnit.Case, async: false

  alias TodoMe.RadixCache.EditDraftStore

  setup do
    previous = Application.get_env(:todo_me, :edit_drafts_path)
    drafts_file = "/tmp/todome_test_edit_drafts_#{System.unique_integer([:positive])}.bin"
    Application.put_env(:todo_me, :edit_drafts_path, drafts_file)

    on_exit(fn ->
      Application.put_env(:todo_me, :edit_drafts_path, previous)
      # The running app's store goes back to the test build's file.
      if Process.whereis(TodoMe.RadixCache.Supervisor), do: restart()
      File.rm(drafts_file)
    end)

    restart()
    {:ok, drafts_file: drafts_file}
  end

  defp carry(title), do: %{uuid: "t-1", editing?: true, draft: %{title: title}, base: %{title: "Kill probe todo"}}

  # The store starts again and reads its file, as at an app's start. The
  # running app's supervisor owns it when the app is up.
  defp restart do
    case Process.whereis(TodoMe.RadixCache.Supervisor) do
      nil ->
        if Process.whereis(EditDraftStore), do: stop_supervised!(EditDraftStore)
        start_supervised!(EditDraftStore)

      sup ->
        :ok = Supervisor.terminate_child(sup, EditDraftStore)
        {:ok, _pid} = Supervisor.restart_child(sup, EditDraftStore)
    end
  end

  test "a put draft is written on the timer and read back by a store started again", %{drafts_file: file} do
    EditDraftStore.put("t-1", carry("Kill probe todo A2"))
    refute File.exists?(file)
    send(EditDraftStore, :save)
    :sys.get_state(EditDraftStore)
    assert File.exists?(file)

    restart()

    assert EditDraftStore.get("t-1") == carry("Kill probe todo A2")
  end

  # Merlinex M-690 (F-570): every put restarted the timer, so steady typing
  # (a key every quarter second) never reached the file until the typist
  # stopped for two seconds, and a death mid-run lost all of it.
  test "steady typing is written within the timer's two seconds, without a pause", %{drafts_file: file} do
    started = System.monotonic_time(:millisecond)

    typed =
      Enum.reduce_while(1..20, "", fn n, _ ->
        title = "steady run #{n}"
        EditDraftStore.put("t-1", carry(title))
        Process.sleep(200)
        if File.exists?(file), do: {:halt, title}, else: {:cont, nil}
      end)

    assert typed, "nothing was written in 4 s of steady typing"
    assert System.monotonic_time(:millisecond) - started < 2_800

    assert %{"t-1" => {:draft, _memex, %{draft: %{title: "steady run " <> _}}}} =
             file |> File.read!() |> :erlang.binary_to_term()
  end

  test "a drop leaves the file at once, without waiting for the timer" do
    EditDraftStore.put("t-1", carry("Saved words"))
    send(EditDraftStore, :save)
    EditDraftStore.drop("t-1")
    :sys.get_state(EditDraftStore)

    restart()

    assert EditDraftStore.get("t-1") == nil
  end

  test "a file that is not a map of drafts is ignored, and the next draft writes over it", %{drafts_file: file} do
    File.write!(file, "not a term")
    restart()
    assert EditDraftStore.get("t-1") == nil

    EditDraftStore.put("t-1", carry("After junk"))
    send(EditDraftStore, :save)
    :sys.get_state(EditDraftStore)
    restart()
    assert EditDraftStore.get("t-1") == carry("After junk")
  end

  # At an app's start the pane's module, where the carry's atoms live, is
  # not loaded yet: the kept draft names atoms the VM has not seen.
  test "a kept draft naming atoms not yet known is read back", %{drafts_file: file} do
    known = :erlang.term_to_binary(%{"t-1" => %{uuid: "t-1", editor_field: :m662_placeholder_zz}})
    File.write!(file, :binary.replace(known, "m662_placeholder_zz", "m662_neverseen_atom"))

    restart()

    assert %{uuid: "t-1", editor_field: field} = EditDraftStore.get("t-1")
    assert Atom.to_string(field) == "m662_neverseen_atom"
  end

  # Merlinex M-675 (F-560): drafts of TODOs gone from their memex, or of a
  # memex whose directory is gone, stayed in the file forever.
  describe "pruning" do
    setup do
      memex_a = "/tmp/todome_test_draft_memex_a_#{System.unique_integer([:positive])}"
      memex_b = "/tmp/todome_test_draft_memex_b_#{System.unique_integer([:positive])}"
      File.mkdir_p!(memex_a)
      File.mkdir_p!(memex_b)
      on_exit(fn -> Enum.each([memex_a, memex_b], &File.rm_rf/1) end)
      {:ok, a: memex_a, b: memex_b}
    end

    test "a refresh of one memex drops its drafts of gone TODOs, and keeps other memexes' and the New TODO dialog's",
         %{a: a, b: b} do
      EditDraftStore.put("t-1", carry("still here"), a)
      EditDraftStore.put("t-gone", carry("deleted elsewhere"), a)
      EditDraftStore.put("t-b", carry("other memex"), b)
      EditDraftStore.put("new_todo_dialog", %{draft: %{title: "half typed"}}, a)

      EditDraftStore.prune(a, ["t-1", "t-2"])
      send(EditDraftStore, :save)
      :sys.get_state(EditDraftStore)
      restart()

      assert EditDraftStore.get("t-1") == carry("still here")
      assert EditDraftStore.get("t-gone") == nil
      assert EditDraftStore.get("t-b") == carry("other memex")
      assert EditDraftStore.get("new_todo_dialog") == %{draft: %{title: "half typed"}}
    end

    test "a start drops drafts of a memex whose directory is gone", %{a: a, b: b} do
      EditDraftStore.put("t-1", carry("kept"), a)
      EditDraftStore.put("t-b", carry("memex replaced"), b)
      send(EditDraftStore, :save)
      :sys.get_state(EditDraftStore)

      File.rm_rf!(b)
      restart()

      assert EditDraftStore.get("t-1") == carry("kept")
      assert EditDraftStore.get("t-b") == nil
    end

    test "a draft kept before drafts named a memex is taken by the memex that holds its TODO, else dropped",
         %{drafts_file: file, a: a} do
      File.write!(file, :erlang.term_to_binary(%{"t-1" => carry("old kept"), "t-old" => carry("old gone")}))
      restart()
      assert EditDraftStore.get("t-old") == carry("old gone")

      EditDraftStore.prune(a, ["t-1"])
      send(EditDraftStore, :save)
      :sys.get_state(EditDraftStore)

      assert %{"t-1" => {:draft, ^a, _}} = file |> File.read!() |> :erlang.binary_to_term()
      restart()
      assert EditDraftStore.get("t-1") == carry("old kept")
      assert EditDraftStore.get("t-old") == nil
    end
  end
end
