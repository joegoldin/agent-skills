#!/usr/bin/env python3
"""Check native RPC command discovery with the actual launcher, without a model."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


pi, local_skills = sys.argv[1:]
local_names = {"agent-skills-nix-config", "writing-agent-skills"}
retired = {"obsidian-cli", "zmx", "writing-skills", "using-garnix-ci", "dotfiles-update", "pixeldrain"}
with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp) / "home"
    for name in ["nix-helper", "my-personal-skill"]:
        directory = home / ".agents/skills" / name
        directory.mkdir(parents=True)
        (directory / "SKILL.md").write_text(f"---\nname: {name}\ndescription: Local fixture.\n---\nBody\n")
    project = Path(tmp) / "checkout"
    (project / ".agents").mkdir(parents=True)
    (project / ".agents/skills").symlink_to(local_skills, target_is_directory=True)
    for cwd, trust, expected in [(tmp, "--no-approve", set()), (project, "--no-approve", set()),
                                 (project, "--approve", local_names)]:
        result = subprocess.run([pi, "--mode", "rpc", "--no-session", "--no-mcp", trust], cwd=cwd,
                                env={**os.environ, "HOME": str(home), "PI_CODING_AGENT_DIR": str(home / ".pi/agent")},
                                input='{"type":"get_commands","id":"skills"}\n',
                                capture_output=True, text=True, timeout=45, check=True)
        events = map(json.loads, result.stdout.splitlines())
        reply = next(e for e in events if e.get("id") == "skills")
        assert reply["success"], reply
        commands = {c["name"]: c for c in reply["data"]["commands"]}
        packaged = commands["skill:nix-helper"]
        assert packaged["sourceInfo"]["origin"] == "package" and packaged["description"] != "Local fixture.", packaged
        assert commands["skill:my-personal-skill"]["description"] == "Local fixture."
        names = [c["name"].removeprefix("skill:") for c in reply["data"]["commands"] if c["name"].startswith("skill:")]
        assert len(names) == len(set(names)), "duplicate skill command"
        names = set(names)
        assert {"brainstorming", "nix-helper", "gh-checks"} <= names
        assert not names & retired, names & retired
        assert names & local_names == expected, names & local_names
        print(f"{trust} {Path(cwd).name}: {len(names)} skills, local={sorted(names & local_names)}")
