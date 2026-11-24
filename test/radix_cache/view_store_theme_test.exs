defmodule TodoMe.RadixCache.ViewStoreThemeTest do
  @moduledoc """
  The theme mode in the chrome store (T-53): what it starts in, that a switch
  is published and saved, and that a restart keeps it. Uses a settings file
  of its own, so it never rewrites the test build's.
  """
  use ExUnit.Case, async: false

  alias TodoMe.RadixCache.{SettingsFile, ViewStore}

  setup do
    case GenServer.whereis(Scenic.PubSub) do
      nil -> start_supervised!(%{id: Scenic.PubSub, start: {Scenic.PubSub, :start_link, [[]]}})
      _running -> :ok
    end

    # A store left by another test module was started with the test build's
    # settings path; this module starts its own.
    if Process.whereis(ViewStore), do: GenServer.stop(ViewStore)

    before = Application.get_env(:todo_me, :settings_path)
    dir = Path.join(System.tmp_dir!(), "todome_theme_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    Application.put_env(:todo_me, :settings_path, Path.join(dir, "settings.json"))

    on_exit(fn ->
      if before,
        do: Application.put_env(:todo_me, :settings_path, before),
        else: Application.delete_env(:todo_me, :settings_path)
    end)

    :ok
  end

  test "with nothing saved it starts at night" do
    start_supervised!(ViewStore)
    assert ViewStore.sync().theme == :night
  end

  test "it starts in the saved mode" do
    {:ok, _} = SettingsFile.update(%{theme: :day})
    start_supervised!(ViewStore)
    assert ViewStore.sync().theme == :day
  end

  test "a switch is published and saved, and the saved zone stays" do
    {:ok, _} = SettingsFile.update(%{time_zone: "Europe/London"})
    start_supervised!(ViewStore)

    ViewStore.set_theme(:day)
    assert ViewStore.sync().theme == :day
    assert SettingsFile.load() == %{time_zone: "Europe/London", theme: :day}

    ViewStore.set_theme(:night)
    assert ViewStore.sync().theme == :night
    assert SettingsFile.load() == %{time_zone: "Europe/London", theme: :night}
  end

  test "a restart keeps the chosen mode" do
    start_supervised!(ViewStore)
    ViewStore.set_theme(:day)
    ViewStore.sync()

    stop_supervised!(ViewStore)
    start_supervised!(ViewStore)
    assert ViewStore.sync().theme == :day
  end

  test "only night and day are modes" do
    assert_raise FunctionClauseError, fn -> apply(ViewStore, :set_theme, [:dusk]) end
  end
end
