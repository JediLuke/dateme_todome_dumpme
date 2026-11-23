defmodule TodoMe.RadixCache.SettingsFileTest do
  # Points the settings path at a file of its own, so it can never rewrite
  # the test build's settings (or a person's).
  use ExUnit.Case, async: false

  alias TodoMe.RadixCache.SettingsFile

  setup do
    before = Application.get_env(:todo_me, :settings_path)
    dir = Path.join(System.tmp_dir!(), "todome_settings_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    path = Path.join(dir, "settings.json")
    Application.put_env(:todo_me, :settings_path, path)

    on_exit(fn ->
      if before,
        do: Application.put_env(:todo_me, :settings_path, before),
        else: Application.delete_env(:todo_me, :settings_path)
    end)

    {:ok, path: path}
  end

  test "the theme mode is a saved setting, beside the time zone" do
    assert :theme in SettingsFile.persisted_keys()
    assert :time_zone in SettingsFile.persisted_keys()
  end

  test "a saved mode loads back as an atom", %{path: path} do
    assert {:ok, ^path} = SettingsFile.update(%{theme: :day})
    assert SettingsFile.load() == %{theme: :day}
    assert File.read!(path) =~ ~s("theme": "day")
  end

  test "saving the mode keeps the saved zone" do
    {:ok, _} = SettingsFile.update(%{time_zone: "Europe/London"})
    {:ok, _} = SettingsFile.update(%{theme: :day})
    assert SettingsFile.load() == %{time_zone: "Europe/London", theme: :day}
  end

  test "saving the zone keeps the saved mode" do
    {:ok, _} = SettingsFile.update(%{theme: :day})
    {:ok, _} = SettingsFile.update(%{time_zone: :system})
    assert SettingsFile.load() == %{time_zone: :system, theme: :day}

    {:ok, _} = SettingsFile.update(%{theme: :night})
    assert SettingsFile.load() == %{time_zone: :system, theme: :night}
  end

  test "an unknown mode in the file is dropped, not trusted", %{path: path} do
    File.write!(path, ~s({"theme": "dusk", "time_zone": "system"}))
    assert SettingsFile.load() == %{time_zone: :system}
  end

  test "a key that is not a setting is never written" do
    {:ok, _} = SettingsFile.update(%{theme: :day, cursor: "abc"})
    assert SettingsFile.load() == %{theme: :day}
  end
end
