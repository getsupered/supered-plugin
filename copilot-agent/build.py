#!/usr/bin/env python3
import json
import re
import sys
import zipfile
from pathlib import Path

AGENT = Path(__file__).resolve().parent
ROOT = AGENT.parent
FILES = ["manifest.json", "ai-plugin.json", "color.png", "outline.png"]

# Copilot allows 8 skills per agent, so related ones share a folder.
SKILLS = {
    "setup-supered": ["setup-supered", "connect-integrations"],
    "build-content-and-guides": ["build-content-and-guides", "manage-announcements"],
    "build-rules-and-boards": ["build-rules-and-boards"],
    "convert-data-audit-to-composite-board": ["convert-data-audit-to-composite-board"],
    "build-action-plans": ["build-action-plans"],
    "analyze-boards": ["analyze-boards", "build-run-queues"],
    "check-crm-changes": ["check-crm-changes"],
    "manage-prompt-library": ["manage-prompt-library", "use-prompt-library"],
}
INSTRUCTIONS_SKILL = "answer-product-questions"
NOT_PACKAGED = "connect-supered-mcp"


def read_skill(name):
    _, frontmatter, body = (ROOT / "skills" / name / "SKILL.md").read_text().split("---\n", 2)
    description = re.search(r"^description: >\n((?:  .*\n)+)", frontmatter, re.M).group(1)
    return " ".join(description.split()), body.strip()


def use_packaged_names(description, body):
    for folder, names in SKILLS.items():
        for name in names:
            if name != folder:
                title = re.search(r"^# (.+)", read_skill(name)[1], re.M).group(1)
                description = re.sub(rf" \([^()]*{name}[^()]*\)", "", description)
                body = body.replace(f"**{name}**", f'**{folder}** ("{title}" section)')
    return description, body


def combine(folder, names):
    descriptions, bodies = zip(*map(read_skill, names))
    description, body = use_packaged_names(" ".join(descriptions), "\n\n".join(bodies))
    assert len(description) <= 1024, f"{folder}: description is over 1,024 characters"
    assert len(body) < 20_000, f"{folder}: body is over 20,000 characters"
    return f"---\nname: {folder}\ndescription: {json.dumps(description, ensure_ascii=False)}\n---\n\n{body}\n"


def main(output):
    listed = {name for names in SKILLS.values() for name in names} | {INSTRUCTIONS_SKILL, NOT_PACKAGED}
    existing = {path.parent.name for path in (ROOT / "skills").glob("*/SKILL.md")}
    assert listed == existing, f"Update SKILLS: {listed ^ existing}"

    agent = json.loads((AGENT / "declarativeAgent.json").read_text())
    assert [s["folder"] for s in agent["agent_skills"]] == [f"skills/{f}" for f in SKILLS], "agent_skills doesn't match SKILLS"
    agent["instructions"] += "\n\n" + read_skill(INSTRUCTIONS_SKILL)[1]
    assert len(agent["instructions"]) <= 8000, "instructions are over 8,000 characters"

    skills = {folder: combine(folder, names) for folder, names in SKILLS.items()}

    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for name in FILES:
            archive.write(AGENT / name, name)
        archive.writestr("declarativeAgent.json", json.dumps(agent, indent=2, ensure_ascii=False))
        for folder, text in skills.items():
            archive.writestr(f"skills/{folder}/SKILL.md", text)
    print(output)


if __name__ == "__main__":
    main(sys.argv[1])
