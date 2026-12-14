# lint-prose

From the checkout, run `nix run .#lint-prose -- draft.md`. With the agent profile installed, use `lint-prose` directly. It reports findings without changing the file or assigning an authorship score.

```fish
lint-prose note.md
lint-prose --mode how-to --style team.json --json runbook.md
cat draft.md | lint-prose --check -
```

## Which checks run?

Every full review calls the upstream AI-writing detector and runs the local `AvoidAI` Vale profile, which also enables six upstream rules. The detector skips empty text, samples outside its 10–10,000-word range, and unsupported scripts; other checks still run. The detector catches document-wide signals and literal patterns. Vale supplies line locations, the custom rules, and style-specific advice. The report prefers located findings to repeated detector samples. Related word-choice rules at the same span produce one finding; a different problem on the same line remains separate.

| `--mode` | Diátaxis checks | Simple English default |
| --- | --- | --- |
| `prose` (default) | None | Off |
| `tutorial`, `how-to` | The selected mode only | Procedural |
| `reference` | Reference | Descriptive |
| `explanation` | Explanation | Off |

Use `--english off`, `descriptive`, `procedural` or `strict` to override the default. Descriptive text has a 25-word sentence limit; procedural and strict checks use 20. These checks do not certify ASD-STE100 compliance. `--context general`, `technical`, `marketing` or `personal` sets the detector context. Technical mode suppresses the local title-case, technical vocabulary and missing-first-person checks.

For a house rule such as a ban on semicolons, supply a JSON file containing `{"mechanics":{"semicolons":"never"}}`. The upstream [house-style schema](https://github.com/conorbronsdon/avoid-ai-writing/blob/v3.41.0/docs/house-style.md) distinguishes mechanics from register. The checker evaluates mechanics; the [skill](../../skills/avoid-ai-writing/SKILL.md) applies register. Joe’s [house style](../../skills/avoid-ai-writing/references/house-style.md) is editorial guidance, not a punctuation gate.

The CLI accepts Markdown and plain-text files. In Markdown, it skips quoted examples (including continuation lines) and code blocks, but checks the prose that follows them. `--json` returns an array with each file’s completed `checks`, `skipped` checks and their reasons, and `findings`. A skipped check is not a clean bill of health. A document-level finding has no invented line number. Exit status is 0 for a completed review, 1 for error-level findings with `--check`, and 2 for input or tool errors. The web upload uses the same program with `--portable`: detector and supplied house mechanics, without Vale. Its report names that smaller set.

## Extend or update the suite

Add a local Vale rule under `styles/`, a positive example in `tests/fixtures/` and a near miss in a clean fixture. If two rules prescribe the same edit, add a combined-report test in `tests/suite.test.js`. Use the upstream [coverage manifest](https://github.com/conorbronsdon/avoid-ai-writing/blob/v3.41.0/vale/AvoidAIWriting/manifest.json) to distinguish rules that match the engine from approximations. Change the revision and hash in `default.nix` to update the engine and its generated styles together. Vale itself comes from nixpkgs. `nix build .#lint-prose` exercises the installed CLI, local fixtures and upstream suites.

[Harper](https://github.com/Automattic/harper) focuses on offline grammar correction. [textlint](https://github.com/textlint/textlint) suits teams writing JavaScript rules. Neither runs the existing Vale rules; neither is required for this suite.
