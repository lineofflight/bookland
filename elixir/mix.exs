defmodule Bookland.MixProject do
  use Mix.Project

  @version "2.0.0"
  @source_url "https://github.com/lineofflight/bookland"

  def project do
    [
      app: :bookland,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      description:
        "Validate, convert, and hyphenate ISBNs offline, using the official ISBN ranges",
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      deps: deps()
    ]
  end

  def application do
    []
  end

  defp package do
    [
      name: "bookland",
      maintainers: ["Hakan Ensari"],
      licenses: ["MIT"],
      links: %{
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md",
        "GitHub" => @source_url,
        "isbn.io" => "https://isbn.io"
      },
      files: ~w(lib priv .formatter.exs mix.exs README.md LICENSE)
    ]
  end

  defp deps do
    []
  end
end
