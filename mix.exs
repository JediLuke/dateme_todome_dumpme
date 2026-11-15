defmodule TodoMe.MixProject do
  use Mix.Project

  def project do
    [
      app: :todo_me,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary] ++ Mix.compilers() ++ spex_compilers(),
      spex: [pattern: "test/spex/**/*_spex.exs", boundary: TodoMe.Spex],
      releases: [
        todo_me: [
          # memelex is `runtime: false` so TodoMe can configure the memex
          # before booting it, but a release only bundles applications it is
          # told about — without this the release shipped with no memelex,
          # no ecto and no sqlite, and died on the first storage call.
          applications: [memelex: :load],
          include_executables_for: [:unix],
          quiet: true
        ]
      ],
      deps: deps()
    ]
  end

  def cli, do: [preferred_envs: [spex: :test]]

  # Mix.Tasks.Compile.Spex ships with sexy_spex, a dev/test-only dependency.
  defp spex_compilers do
    if Mix.env() in [:dev, :test], do: [:spex], else: []
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application do
    [
      mod: {TodoMe.App, []},
      extra_applications: if(Mix.env() in [:dev, :test], do: [:scenic_mcp], else: [])
    ]
  end

  defp deps do
    [
      constellation_dep(
        :scenic,
        "scenic",
        "https://github.com/Jediluke/scenic.git",
        "731293499f98ae4364db796468fb8a4ecbd714a2",
        override: true
      ),
      constellation_dep(
        :scenic_driver_local,
        "scenic_driver_local",
        "https://github.com/JediLuke/scenic_driver_local.git",
        "97d241c464ef7aee7a749a839b3e2df63cdf6a82",
        override: true
      ),
      constellation_dep(
        :scenic_widget_contrib,
        "scenic-widget-contrib",
        "https://github.com/JediLuke/scenic-widget-contrib.git",
        "dae0a0472baf354704a60bbb030c8f68d1166dd5",
        override: true
      ),

      # memelex is a path dependency because the required revision is not pushed.
      # It is booted explicitly by TodoMe after embedding configuration is set.
      {:memelex, path: memelex_path(), runtime: false, override: true},
      # The embeddable calendar, developed alongside TodoMe — its first host.
      {:calendex, path: calendex_path()},
      {:event_bus, "~> 1.7.0"},
      {:elixir_uuid, "~> 1.2"},
      {:font_metrics, "~> 0.5"},
      {:truetype_metrics, "~> 0.6"},
      {:struct_access, "~> 1.1.2"},
      {:nimble_options, "~> 1.0", override: true},
      {:elixir_make, "~> 0.6", override: true},
      {:boundary, "~> 0.10", runtime: false},
      {:jason, "~> 1.4"},
      constellation_dep(
        :sexy_spex,
        "spex",
        "https://github.com/JediLuke/spex.git",
        "fc1c21f74913c9d6899821b8265b1607c505b48b",
        only: [:test, :dev],
        override: true
      ),
      constellation_dep(
        :scenic_mcp,
        "scenic_mcp_experimental",
        "https://github.com/scenic-contrib/scenic_mcp_experimental.git",
        "8ebf0c6a3709fba0beae9a05d4454c60c5acee09",
        only: [:dev, :test],
        override: true
      )
    ]
  end

  # Pinned git revisions are the default for standalone builds. Set
  # TODOME_LOCAL_DEPS=1 to use constellation checkouts under TODOME_DEPS_BASE.
  @deps_base System.get_env(
               "TODOME_DEPS_BASE",
               "/home/jedi/Telamon/telamon-home-backup/workbench/flx"
             )

  defp memelex_path, do: Path.join(@deps_base, "memelex")

  # calendex lives beside the workbench, not in the constellation backup —
  # it is new, actively developed, and has no pinned revision yet.
  defp calendex_path do
    System.get_env("CALENDEX_PATH", Path.expand("../../calendex", __DIR__))
  end

  defp constellation_dep(name, dir, git, ref, opts) do
    source =
      if System.get_env("TODOME_LOCAL_DEPS") in ["1", "true"] do
        [path: Path.join(@deps_base, dir)]
      else
        [git: git, ref: ref]
      end

    {name, Keyword.merge(source, opts)}
  end
end
