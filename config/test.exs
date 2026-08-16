import Config

config :logger, level: :warning

config :memelex,
  active?: true,
  environment: %{
    name: "TodoMeTest",
    memex_directory: "/tmp/todome_test_memex"
  }

config :todo_me, test_window_size: {1680, 1005}
config :scenic_mcp, port: 9985, app_name: "TodoMe (test)"
