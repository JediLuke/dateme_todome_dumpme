import Config

config :scenic, :assets, module: TodoMe.Assets

config :memelex, active?: true

# A paste that isn't valid UTF-8 crashed the text field (QA B-445).
config :scenic_widget_contrib, clipboard_adapter: TodoMe.GUI.Clipboard

config :logger, level: :info
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

import_config "#{config_env()}.exs"
