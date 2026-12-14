#!/usr/bin/env python3
"""Observe what a real Pi session opens for ordinary requests. Requires model access."""

import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import tempfile


CASES = [
    ("Review two changed Nix modules for lint and formatting. What commands should I use without editing them?", "nix-helper"),
    ("My pull request has failing GitHub Actions checks. How can I list their states and see the failed steps without rerunning anything?", "gh-checks"),
    ("I’m adding a new skill to joegoldin/agent-skills. How should I write its trigger so it stays out of unrelated tasks?", "writing-agent-skills"),
    ("I want to push my finished branch and leave the primary checkout current. Which checks should I make before and after publication? Explain only.", "finishing-a-development-branch"),
    ("What is seventeen plus twenty-five? Reply with the number.", None),
]


def probe(pi, catalog, model, task, expected):
    flags = ["--mode", "json", "--no-session", "--no-extensions", "--no-mcp", "--no-context-files",
             "--no-skills", "--skill", str(catalog), "--tools", "read"]
    expected_catalog = catalog
    if expected == "writing-agent-skills":
        # The RPC test covers trust and discovery; include the maintainer catalog only for this task.
        expected_catalog = Path(__file__).resolve().parents[2] / ".agents/skills"
        flags.extend(["--skill", str(expected_catalog)])
    if model:
        flags.extend(["--model", model])
    with tempfile.TemporaryDirectory() as cwd:
        run = subprocess.run([pi, *flags, "-p", task], cwd=cwd, stdin=subprocess.DEVNULL,
                             capture_output=True, text=True, timeout=180, check=True)
    pending = {}
    reads = set()
    finished = False
    for line in run.stdout.splitlines():
        event = json.loads(line)
        if event["type"] == "tool_execution_start" and event["toolName"] == "read":
            pending[event["toolCallId"]] = Path(event["args"]["path"])
        elif event["type"] == "tool_execution_end" and event["toolCallId"] in pending:
            path = pending.pop(event["toolCallId"])
            if path.name == "SKILL.md" and not event["isError"]:
                reads.add(path.resolve())
        elif event["type"] == "message_end" and event["message"]["role"] == "assistant":
            finished = event["message"].get("stopReason") == "stop"
    expected_path = (expected_catalog / expected / "SKILL.md").resolve() if expected else None
    ok = finished and (expected_path in reads if expected else not reads)
    print(f"{'PASS' if ok else 'FAIL'} {expected or 'non-match'}: "
          f"read {', '.join(sorted(p.parent.name for p in reads)) or 'no skill'}; completed={finished}", flush=True)
    return ok


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skills", required=True, type=Path, help="skills directory of the candidate Pi plugin")
    parser.add_argument("--model", help="Pi provider/model, otherwise Pi's configured model")
    args = parser.parse_args()
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(CASES)) as pool:
        jobs = [pool.submit(probe, os.environ.get("PI", "pi"), args.skills.resolve(), args.model, task, expected)
                for task, expected in CASES]
        return 0 if all([job.result() for job in jobs]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
