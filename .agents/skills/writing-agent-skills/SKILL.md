---
name: writing-agent-skills
description: Write or revise a skill in the joegoldin/agent-skills catalog. Use when choosing its trigger, editing instructions, or testing which tasks load it.
---

# Writing a skill for this repository

Put a skill under `skills/<name>/` if it should ship to the four agents. Put
maintainer instructions under `.agents/skills/<name>/` if they should load
only in this checkout. Neither needs a registry entry. See
[agent-skills-nix-config](../agent-skills-nix-config/SKILL.md) for sidecars,
platform restrictions, subagents and checks.

The description is what the model sees before opening the file. Name the task
that needs this skill and distinguish it from its nearest neighbor. Keep it
on one line, at most 300 characters. Put steps in the body, not in the trigger.

Start with the decision or command that a capable agent would otherwise miss.
Use a relative link for a long reference and say when to open it. Don’t repeat
shared permissions or the working agreement. A skill explains how to do work;
it does not authorize that work.

Pi advertises the descriptions and supplies `/skill:name` itself. Don’t add
an extension or a prompt alias. For a manual-only skill, see `brainstorming`:
`disable-model-invocation: true` hides it from the model’s automatic listing
without removing its command.

For a trigger change, test a matching task and a nearby non-match against
the built catalog. [Testing a skill](testing.md) distinguishes registration,
model selection and actual reads. Run `nix flake check` before release.
