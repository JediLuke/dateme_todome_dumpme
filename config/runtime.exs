import Config

if config_env() != :test do
  memex_dir =
    System.get_env("TODOME_MEMEX_DIR", Path.expand("~/.todome/memex/TodoMeDev"))

  memex_name = System.get_env("TODOME_MEMEX_NAME", "TodoMeDev")

  config :memelex,
    environment: %{name: memex_name, memex_directory: memex_dir}
end

case System.get_env("TODOME_MODE") do
  nil -> :ok
  "standalone" -> config :todo_me, runtime_mode: :standalone
  "headless" -> config :todo_me, runtime_mode: :headless
  other -> raise ArgumentError, "invalid TODOME_MODE: #{inspect(other)}"
end
