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
        "0b3ff9b8b9fb1a087a7446f770d7f4c6a031edc6",
        override: true
      ),

      # memelex is a path dependency because the required revision is not pushed.
      # It is booted explicitly by TodoMe after embedding configuration is set.
      {:memelex, path: memelex_path(), runtime: false, override: true},
      # The embeddable calendar, developed alongside TodoMe — its first host.
      calendex_dep("7f4fa5e4b005d881dc8d3618cba64cc47e315d21"),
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
        "a668c2302e9f37257050982e6f74be3bb8e1c25c",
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
               "/home/jedi/workbench/flx"
             )

  defp memelex_path, do: Path.join(@deps_base, "memelex")

  # calendex lives in its own repository (github.com/JediLuke/calendex since
  # 2026-12-22); its pinned revision is fetched from there. CALENDEX_PATH (or
  # TODOME_LOCAL_DEPS=1, the local checkout) builds against a working copy
  # instead. calendex pins its own scenic-widget-contrib; TodoMe's
  # `override: true` above decides.
  @calendex_repo "https://github.com/JediLuke/calendex.git"
  @calendex_local "/home/jedi/workbench/flx/calendex"

  defp calendex_dep(ref) do
    path =
      case System.get_env("CALENDEX_PATH") do
        path when path in [nil, ""] ->
          if System.get_env("TODOME_LOCAL_DEPS") in ["1", "true"], do: @calendex_local

        path ->
          path
      end

    if path, do: {:calendex, path: path}, else: {:calendex, git: @calendex_repo, ref: ref}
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
