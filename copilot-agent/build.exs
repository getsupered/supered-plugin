Code.require_file("package.ex", __DIR__)

case System.argv() do
  [output] ->
    CopilotAgent.Package.write!(output)
    IO.puts("Wrote #{output}")

  _ ->
    IO.puts(:stderr, "Usage: elixir copilot-agent/build.exs <output.zip>")
    System.halt(1)
end
