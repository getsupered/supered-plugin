defmodule CopilotAgent.Package do
  @agent_dir __DIR__
  @skills_dir Path.join(__DIR__, "../skills")
  @files ~w(manifest.json ai-plugin.json color.png outline.png)

  # Copilot allows 8 skills per agent, so related ones share a folder.
  @skills [
    {"setup-supered", ~w(setup-supered connect-integrations)},
    {"build-content-and-guides", ~w(build-content-and-guides manage-announcements)},
    {"build-rules-and-boards", ~w(build-rules-and-boards)},
    {"convert-data-audit-to-composite-board", ~w(convert-data-audit-to-composite-board)},
    {"build-action-plans", ~w(build-action-plans)},
    {"analyze-boards", ~w(analyze-boards build-run-queues)},
    {"check-crm-changes", ~w(check-crm-changes)},
    {"manage-prompt-library", ~w(manage-prompt-library use-prompt-library)}
  ]
  @instructions_skill "answer-product-questions"
  @not_packaged "connect-supered-mcp"

  def write!(output) do
    agent =
      @agent_dir
      |> Path.join("declarativeAgent.json")
      |> File.read!()
      |> JSON.decode!()

    files = Enum.map(@files, &{&1, File.read!(Path.join(@agent_dir, &1))})
    entries = files ++ build_entries(agent, read_skill_files())

    {:ok, _} =
      :zip.create(
        String.to_charlist(output),
        Enum.map(entries, fn {name, bytes} -> {String.to_charlist(name), bytes} end)
      )
  end

  def build_entries(agent, skill_files) do
    validate_names!(Enum.map(skill_files, fn {name, _skill_md} -> name end))
    skills = Map.new(skill_files, fn {name, skill_md} -> {name, parse_skill(name, skill_md)} end)
    folders = Enum.map(@skills, fn {folder, _names} -> %{"folder" => "skills/#{folder}"} end)

    agent =
      agent
      |> Map.update!("instructions", &(&1 <> "\n\n" <> skills[@instructions_skill].body))
      |> Map.put("agent_skills", folders)

    validate_length!(agent["instructions"], 8_000, "The agent instructions")

    packaged =
      Enum.map(@skills, fn {folder, names} ->
        {"skills/#{folder}/SKILL.md", combine(folder, names, skills)}
      end)

    [{"declarativeAgent.json", JSON.encode!(agent)} | packaged]
  end

  defp read_skill_files do
    @skills_dir
    |> Path.join("*/SKILL.md")
    |> Path.wildcard()
    |> Enum.map(fn path -> {path |> Path.dirname() |> Path.basename(), File.read!(path)} end)
  end

  defp parse_skill(name, skill_md) do
    with ["", frontmatter, body] <- String.split(skill_md, ~r/^---\n/m, parts: 3),
         [description] <- capture(~r/^description: >\n((?:  .*\n)+)/m, frontmatter),
         [title] <- capture(~r/^# (.+)$/m, body) do
      description = description |> String.split() |> Enum.join(" ")
      %{title: title, description: description, body: String.trim(body)}
    else
      _ -> raise "#{name} needs a \"description: >\" block and a \"# \" heading"
    end
  end

  defp capture(regex, text), do: Regex.run(regex, text, capture: :all_but_first)

  defp combine(folder, names, skills) do
    parts = Enum.map(names, &skills[&1])

    description =
      parts
      |> Enum.map_join(" ", & &1.description)
      |> remove_renamed_asides()

    body =
      parts
      |> Enum.map_join("\n\n", & &1.body)
      |> use_packaged_names(skills)

    validate_length!(description, 1_024, "The #{folder} description")
    validate_length!(body, 19_999, "The #{folder} body")

    "---\nname: #{folder}\ndescription: #{JSON.encode!(description)}\n---\n\n#{body}\n"
  end

  defp remove_renamed_asides(description) do
    Enum.reduce(renamed(), description, fn {name, _folder}, acc ->
      String.replace(acc, ~r/ \([^()]*#{name}[^()]*\)/, "")
    end)
  end

  defp use_packaged_names(body, skills) do
    Enum.reduce(renamed(), body, fn {name, folder}, acc ->
      String.replace(acc, "**#{name}**", ~s|**#{folder}** ("#{skills[name].title}" section)|)
    end)
  end

  defp renamed do
    for {folder, names} <- @skills, name <- names, name != folder, do: {name, folder}
  end

  defp validate_names!(names) do
    packaged = Enum.flat_map(@skills, fn {_folder, names} -> names end)
    expected = [@instructions_skill, @not_packaged | packaged]

    case {names -- expected, expected -- names} do
      {[], []} ->
        :ok

      {added, missing} ->
        raise "Update @skills. Not listed: #{inspect(added)}. Not in skills/: #{inspect(missing)}"
    end
  end

  defp validate_length!(text, max, label) do
    if String.length(text) > max, do: raise("#{label} can't be over #{max} characters")
  end
end
