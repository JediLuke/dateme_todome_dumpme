import Config

config :logger, level: :warning

config :memelex,
  active?: true,
  environment: %{
    name: "TodoMeTest",
    memex_directory: "/tmp/todome_test_memex"
  }

config :todo_me,
  test_window_size: {1680, 1005},
  # Never a person's real defaults: spex save and delete this file.
  settings_path: "/tmp/todome_test_settings.json",
  # The unsaved Edit drafts (Merlinex M-662), as disposable as the settings.
  edit_drafts_path: "/tmp/todome_test_edit_drafts.bin",
  # How often the store looks for a new day (QA B-052); spex 49 waits on it.
  day_check_ms: 250

config :scenic_mcp, port: 9985, app_name: "TodoMe (test)"
