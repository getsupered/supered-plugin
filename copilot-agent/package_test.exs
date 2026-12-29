Code.require_file("package.ex", __DIR__)
ExUnit.start()

defmodule CopilotAgent.PackageTest do
  use ExUnit.Case, async: true

  alias CopilotAgent.Package

  @names ~w(
    analyze-boards answer-product-questions build-action-plans build-content-and-guides build-rules-and-boards
    build-run-queues check-crm-changes connect-integrations connect-supered-mcp convert-data-audit-to-composite-board
    manage-announcements manage-prompt-library setup-supered use-prompt-library
  )

  defp skill(name, opts) do
    description = Keyword.get(opts, :description, "About #{name}.")
    body = Keyword.get(opts, :body, "Body of #{name}.")

    {name,
     "---\nname: #{name}\ndescription: >\n  #{description}\nmetadata:\n  surfaces: mcp\n---\n\n# Title of #{name}\n\n#{body}\n"}
  end

  defp skill_files(overrides \\ %{}), do: Enum.map(@names, &skill(&1, Map.get(overrides, &1, [])))

  defp build(skill_files) do
    %{"instructions" => "Base."}
    |> Package.build_entries(skill_files)
    |> Map.new()
  end

  test "adds the product questions skill to the instructions" do
    entries = build(skill_files(%{"answer-product-questions" => [body: "Search first."]}))
    agent = JSON.decode!(entries["declarativeAgent.json"])

    assert agent["instructions"] ==
             "Base.\n\n# Title of answer-product-questions\n\nSearch first."
  end

  test "packages every folder the agent lists, within Copilot's limit of 8" do
    entries = build(skill_files())
    agent = JSON.decode!(entries["declarativeAgent.json"])
    folders = Enum.map(agent["agent_skills"], & &1["folder"])
    expected = ["declarativeAgent.json" | Enum.map(folders, &"#{&1}/SKILL.md")]

    assert length(folders) == 8
    assert Enum.sort(Map.keys(entries)) == Enum.sort(expected)
  end

  test "combines related skills under one name and description" do
    overrides = %{
      "analyze-boards" => [description: "Answer board questions.", body: "Pick a tool."],
      "build-run-queues" => [description: "Create a run queue.", body: "Pick a board."]
    }

    assert build(skill_files(overrides))["skills/analyze-boards/SKILL.md"] == """
           ---
           name: analyze-boards
           description: "Answer board questions. Create a run queue."
           ---

           # Title of analyze-boards

           Pick a tool.

           # Title of build-run-queues

           Pick a board.
           """
  end

  test "points references to a combined skill at the folder that holds it" do
    overrides = %{
      "build-rules-and-boards" => [
        description: "Requires a CRM (see connect-integrations). Keeps (this).",
        body: "Run **connect-integrations** first."
      ]
    }

    skill = build(skill_files(overrides))["skills/build-rules-and-boards/SKILL.md"]

    assert skill =~ ~s|description: "Requires a CRM. Keeps (this)."|
    assert skill =~ ~s|Run **setup-supered** ("Title of connect-integrations" section) first.|
  end

  test "raises when a skill is added" do
    files = [skill("new-skill", []) | skill_files()]

    assert_raise RuntimeError, ~r/Not listed: \["new-skill"\]/, fn -> build(files) end
  end

  test "raises when a skill is removed" do
    files = List.keydelete(skill_files(), "analyze-boards", 0)

    assert_raise RuntimeError, ~r/Not in skills\/: \["analyze-boards"\]/, fn -> build(files) end
  end

  test "raises when a skill has no description" do
    files =
      List.keystore(
        skill_files(),
        "check-crm-changes",
        0,
        {"check-crm-changes", "---\nname: a\n---\n\n# Title\n"}
      )

    assert_raise RuntimeError, ~r/check-crm-changes needs a "description: >" block/, fn ->
      build(files)
    end
  end

  test "raises when the instructions are over Copilot's limit" do
    files = skill_files(%{"answer-product-questions" => [body: String.duplicate("x", 8_000)]})

    assert_raise RuntimeError, ~r/instructions can't be over 8000/, fn -> build(files) end
  end

  test "raises when a description is over Copilot's limit" do
    files = skill_files(%{"check-crm-changes" => [description: String.duplicate("x", 1_025)]})

    assert_raise RuntimeError, ~r/check-crm-changes description can't be over 1024/, fn ->
      build(files)
    end
  end

  test "raises when a body is over Copilot's limit" do
    files = skill_files(%{"check-crm-changes" => [body: String.duplicate("x", 20_000)]})

    assert_raise RuntimeError, ~r/check-crm-changes body can't be over 19999/, fn ->
      build(files)
    end
  end
end
