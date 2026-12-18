defmodule LiveSearchSelect.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/coilardium/live_search_select"

  # Colocated hooks (LiveView 1.1). Findings from `Phoenix.LiveView.ColocatedJS` and its compiler:
  # * `~H` extracts <script :type={Phoenix.LiveView.ColocatedHook}> at compile time into
  #   `_build/$ENV/phoenix-colocated/<otp_app>/<Module>/line_HASH.js`.
  # * The per-app `index.js` manifest is written by the `:phoenix_live_view` Mix compiler
  #   *of the project that owns the hooks*. A path or hex dependency is compiled with its own
  #   mix.exs, so this library MUST list the compiler below, or the consumer's bundle gets
  #   no `phoenix-colocated/live_search_select` entry point (verified in demo/).
  # * Consumers need the compiler in their own mix.exs and an esbuild alias for
  #   `phoenix-colocated` (both are in the default Phoenix 1.8 generator output).
  def project do
    [
      app: :live_search_select,
      version: @version,
      elixir: "~> 1.15",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      deps: deps(),
      description:
        "A searchable, infinitely scrolling, form-integrated, CSS-themeable select for Phoenix LiveView.",
      package: package(),
      docs: docs(),
      source_url: @source_url
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:phoenix_live_view, "~> 1.1"},
      {:phoenix_html, "~> 4.1"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:jason, "~> 1.4", only: [:dev, :test]},
      {:ecto, "~> 3.12", only: :test},
      {:phoenix_ecto, "~> 4.6", only: :test},
      {:bandit, "~> 1.5", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      maintainers: ["coilardium"],
      links: %{"Source" => @source_url},
      files: ~w(lib priv mix.exs README.md CHANGELOG.md LICENSE .formatter.exs)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "guides/styling.md", "CHANGELOG.md"],
      source_ref: "v#{@version}",
      source_url: @source_url
    ]
  end
end
