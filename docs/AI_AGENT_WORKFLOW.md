# AI Agent Workflow — Google Antigravity

## 1. Working agreement

Use Google Antigravity as the primary coding agent. The agent may inspect, edit, run commands, and test within the repository, but must follow `AGENTS.md` and `.agent/rules/`.

The developer reviews all diffs and owns final decisions. Do not grant broad permissions or approve destructive commands blindly.

## 2. Start of every task

The agent must:
1. Read `AGENTS.md`.
2. Read the relevant product, architecture, data, design, and testing docs.
3. Inspect `git status` and existing code.
4. Identify the task's acceptance criteria.
5. Propose the smallest coherent implementation plan.

## 3. Task execution

- Work one milestone at a time.
- Avoid parallel agents editing overlapping files.
- Do not implement later milestones without approval.
- Do not add dependencies without a clear reason.
- Ask before changing package versions, app identifiers, signing configuration, or Firebase project configuration.
- Never place secrets in source files, prompts, logs, screenshots, or commits.

## 4. Evidence

For each milestone, report:
- Files created/modified.
- User-visible behaviour.
- Tests added.
- Commands executed.
- Actual test/analyzer/build outcomes.
- Known limitations and follow-up tasks.

A successful compile does not prove a feature works end-to-end.

## 5. Antigravity usage

Keep the repository instructions in `AGENTS.md` as the portable source of truth. Use the `.agent/rules/` and `.agent/workflows/` files as supporting project guidance where the installed Antigravity version recognises them. If the IDE does not load these paths automatically, open the files in the agent context or configure the corresponding workspace rules/workflows through Antigravity's UI. Do not assume unsupported configuration is active.

## 6. Prompt template

```text
Read AGENTS.md and the relevant docs first.
Inspect the current repository and git status.
Implement only: [one specific feature].
Acceptance criteria:
- [criterion 1]
- [criterion 2]
- [criterion 3]

Do not change unrelated files or dependencies.
Add tests for important behaviour.
Run formatter, analyzer, and tests.
Report exact files changed, commands/results, and known limitations.
Do not claim completion without verification.
```
