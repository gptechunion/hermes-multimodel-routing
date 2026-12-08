---
name: dev-delegation-contract
description: Use when delegating substantial dev work. Contract + review.
version: 1.0.0
author: hermes-multimodel-routing
license: MIT
metadata:
  hermes:
    tags: [delegation, multi-model, development, review]
    related_skills: [hermes-agent]
---

# Development contract for delegated work

## When to Use

Load this before handing a real development task to a subagent (`dev` or `deep` route).
Skip it for everyday chores and non-technical requests. Project rules (AGENTS.md,
HERMES.md, CLAUDE.md) always win over this contract.

## Picking the mode

- **Simple request / small edit:** the main model does it itself. `fast` only for an
  independent routine subtask that actually needs a model.
- **Normal development:** the main model writes a short spec, implements, runs the checks.
  `dev` is for a separate module, parallel work, or an independent review.
- **Hard development:** `deep` gets it immediately (architecture, tricky logic, debugging)
  and may design and build it in one context. `dev` takes only clearly separated parts.
  The main model integrates and verifies.
- **Review:** the main model checks the diff and test output. For significant changes
  (especially ones written by `deep`) a separate `dev` reviews the real code against the
  spec in a fresh context. Small changes need no extra reviewer.
- **Failure:** pass the exact defect and minimal evidence back. A complex cause or a
  second failure escalates to `deep`.
- **Computer actions:** main model + tools, verify the result of each action. Never
  repeat a side-effecting action after an error without checking the state first.

## What to hand the subagent

Goal, allowed changes, project rules and architecture, acceptance criteria, the files
involved, and the commands that prove it works. A short spec, not the chat history.

## Order of work

1. Read AGENTS.md / HERMES.md / CLAUDE.md and check the project state (`git status`).
2. Build the smallest solution that works. Don't change architecture, contracts or
   dependencies on your own; don't touch the user's uncommitted work.
3. Bug: reproduce it first. Feature: check the key scenarios and edge cases. Run the
   project's tests, build and linter.
4. Read the actual diff. Never weaken tests to make them pass. An independent reviewer
   answers PASS, FAIL or NOT_VERIFIED with evidence and doesn't rewrite requirements.
5. Finish only when the criteria are confirmed; say plainly what wasn't verified. No
   progress after two targeted fixes means escalate or report the blocker.

## Never

- Edit the same files from two subagents at once.
- Deploy, publish, delete, spend money or do anything irreversible without the user's
  explicit permission.
