# Test the candidate, not the installed profile

From the repository root, `nix flake check` tests Pi’s native registration,
manual-only commands, and project-local discovery without contacting a model.
For model behavior, use the pinned base Pi and only the candidate skills:

```fish
set pi_base (nix build --inputs-from . --no-link --print-out-paths pi-nix#coding-agent-bun)/bin/pi
set catalog (nix build --no-link --print-out-paths .#pi-plugin)/skills
env PI=$pi_base python3 tests/skill-triggers/run.py --skills $catalog
env PI=$pi_base python3 tests/skill-triggers/live_reads.py --skills $catalog
```

The first suite asks which descriptions fit the tasks in `cases.json`. The
second gives Pi ordinary requests and checks successful reads of the actual
candidate `SKILL.md` files (plus a non-match). Both need a configured model.
Use `--model` on the live-read suite to select one explicitly. A model saying
it would load a skill is not evidence that it opened the file.

Add cases where the skill should and should not load. For a repo-local skill,
test in a trusted project; don’t put it in the global catalog to make a test
pass.

## Does the wording do what you meant?

For guidance that shapes behaviour, test the wording itself before running a
whole task:

1. One fresh-context sample per call: a raw API call, or a single-shot
   subagent. The system prompt is the realistic context the guidance lives in
   (the whole skill, not the sentence alone); the user message is a task that
   invites the failure.
2. Include a no-guidance control. If the control does not show the failure,
   there is nothing to fix; don't write the guidance.
3. Five or more samples per variant. One sample says little.
4. Read every flagged result yourself. Quoted examples and template echoes
   look like hits to a script.
5. Watch the spread. Guidance that works makes the samples converge; five
   different readings in five samples means the wording is not binding yet.

## Does it work on a real task?

Give a subagent a realistic task the skill is for, with the skill available,
and read what it does. Then give it a task the skill is not for, and check it
stays out of the way. Variation matters more than repetition: an edge case the
skill doesn't cover teaches more than the happy path run twice.
