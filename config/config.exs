import Config

config :scenic, :assets, module: TodoMe.Assets

config :memelex, active?: true

config :logger, level: :info
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

import_config "#{config_env()}.exs"
