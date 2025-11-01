defmodule PsionConverter.MixProject do
  use Mix.Project

  def project do
    [
      app: :psion_converter,
      version: "0.1.0",
      elixir: "~> 1.18",
      license: "MIT",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      escript: escript(),
      source_url: "https://github.com/4bakker/psion_converter"
    ]
  end

  defp escript do
    [
      main_module: PsionConverter.CLI,
      name: "psion_converter"
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # {:dep_from_hexpm, "~> 0.3.0"},
      # {:dep_from_git, git: "https://github.com/elixir-lang/my_dep.git", tag: "0.1.0"}
    ]
  end
end
