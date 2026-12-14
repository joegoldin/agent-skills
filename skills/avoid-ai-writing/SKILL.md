---
name: avoid-ai-writing
description: Review or rewrite prose in Joe’s voice. Use for outward-facing drafts, AI-ism audits, prose craft, Diátaxis documentation, and Simplified Technical English.
allowed-tools: Bash(lint-prose) Bash(lint-prose:*)
---

# Edit for a human voice

Read the passage for meaning first. Who is speaking, to whom, and about what? When writing as Joe for someone else, use the [house style](references/house-style.md). If he supplies an edit or example for this audience, prefer it to the general guide. Preserve facts, uncertainty and the difference between a personal recommendation and a team decision. A detector cannot tell you who wrote a sentence.

- **Detect:** Quote the words that caught your attention and explain their effect. Separate clear mistakes, such as leaked chatbot citations, from matters of taste. Leave the text alone.
- **Rewrite** (default): Return the revised text and a short account of the changes. Replace vague praise with facts already in the draft. Cut empty transitions; leave useful ones. Read the revision once more for lost details and newly repetitive phrasing.
- **Edit a file:** Change only the passages that need work. Leave quotations, code and attributed text intact. Re-read the edited file and report the locations changed rather than printing it back.

For a full audit, use the [pattern catalog](references/patterns.md), including severity and exceptions for examples that *quote* a pattern. For a requested voice or genre, consult the [audience and voice profiles](references/profiles.md). A recurring pattern matters more than an isolated word.

For documentation, choose the reader’s task with the [Diátaxis compass](references/diataxis.md). For controlled technical language use the [Simple English guide](references/simple-english.md). For prose that needs rhythm rather than cuts, use [prose craft](references/prose-craft.md).

Run `lint-prose` on the draft before and after editing. The default combines AI-writing checks; a documentation mode adds its Diátaxis and applicable Simple English checks to the same report:

```sh
lint-prose draft.md
lint-prose --mode how-to --json runbook.md
```

A supplied `--style team.json` checks its `mechanics`; apply its `register` instructions by reading for meaning. Do not treat a lint finding as evidence of authorship. If the full CLI is unavailable in the web upload, run `node scripts/lint-prose.js --portable draft.md` from the skill directory and review the documentation references by hand. Identify the checks that actually ran.
