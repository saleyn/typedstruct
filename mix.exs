defmodule TypedStruct.MixProject do
  use Mix.Project

  @version "0.6.3"
  @repo_url "https://github.com/saleyn/typedstruct"

  def project do
    [
      app: :typedstruct,
      version: @version,
      elixir: "~> 1.13",
      start_permanent: false,
      deps: deps(),
      elixirc_paths: elixirc_paths(),

      # Tools
      dialyzer: dialyzer(),
      test_coverage: [tool: ExCoveralls],
      cli: cli(),

      # Docs
      name: "TypedStruct",
      docs: [
        extras: [
          "README.md": [title: "Overview"],
          "ecto.md": [title: "Ecto Integration"],
          "CHANGELOG.md": [title: "Changelog"],
          "CONTRIBUTING.md": [title: "Contributing"],
          "LICENSE.md": [title: "License"],
        ],
        assets: %{"assets" => "assets"},
        main: "readme",
        source_url: @repo_url,
        source_ref: "v#{@version}",
        formatters: ["html"]
      ],

      # Package
      package: package(),
      description:
        "A library for defining structs and records with automatic type inference."
    ]
  end

  def application do
    [mod: {TypedStruct.Application, []}]
  end

  defp deps do
    [
      # Development and test dependencies
      {:ex_check, "~> 0.17", only: :dev, runtime: false},
      {:credo, "~> 1.0", only: :dev, runtime: false},
      {:dialyxir, "~> 1.0", only: :dev, runtime: false},
      {:excoveralls, ">= 0.0.0", only: :test, runtime: false},
      {:mix_test_watch, ">= 0.0.0", only: :test, runtime: false},
      {:ex_unit_notifier, ">= 0.0.0", only: :test, runtime: false},
      # Project dependencies

      # Documentation dependencies
      {:ex_doc, ">= 0.0.0", only: [:dev, :docs], runtime: false}
    ]
  end

  defp elixirc_paths(), do: (Mix.env() == :test && ["lib", "test"]) || ["lib"]

  # Dialyzer configuration
  defp dialyzer do
    [
      # Use a custom PLT directory for continuous integration caching.
      plt_core_path: System.get_env("PLT_DIR"),
      plt_file: plt_file(),
      plt_add_deps: :app_tree,
      flags: [
        :unmatched_returns,
        :error_handling
      ],
      ignore_warnings: ".dialyzer_ignore"
    ]
  end

  defp plt_file do
    case System.get_env("PLT_DIR") do
      nil -> nil
      plt_dir -> {:no_warn, Path.join(plt_dir, "typedstruct.plt")}
    end
  end

  def cli do
    [
      preferred_envs: [
        # Run mix test.watch in `:test` env.
        "test.watch": :test,
        # Always run Coveralls Mix tasks in `:test` env.
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test,
        # Use a custom env for docs.
        docs: :docs
      ]
    ]
  end

  defp package do
    [
      files:    ~w(lib assets .formatter.exs mix.* *.md),
      licenses: ["MIT"],
      maintainers: ["Serge Aleynikov"],
      keywords:    ["elixir", "macro", "type", "schema", "typedstruct", "typedrecord", "typedschema"],
      links: %{
        "Changelog" => "https://hexdocs.pm/typedstruct/changelog.html",
        "GitHub" => @repo_url
      }
    ]
  end

end
