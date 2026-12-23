---
name: handoff
description: Write a short handoff so a fresh session can take over from this one.
argument-hint: "[what the next session is for]"
disable-model-invocation: true
---

# Handoff

The next session is for: $ARGUMENTS

If that is empty, it continues the open work here. If it names something, keep
only what that needs.

## 1. Check, don't remember

Look up the state you are about to describe: branch, uncommitted and unpushed
work, open PRs and CI, processes you started that still run. Finish nothing
and change nothing: no commit, push or cleanup.

## 2. Write it

One file, `~/.claude/handoffs/YYYY-MM-DD-HHMM-<short-topic>.md`, never in a
repo. Aim for one page: the reader pays for every line, and it can look up
what is written elsewhere. In this order, leaving out what is empty:

- **Written** when, in which directory and branch. Say that state may have
  moved on since: check it before acting on it.
- **Goal**: what the user wants in the end, in their words where they matter.
- **Next step**: the first concrete thing to do.
- **State**: done, half-done, not started. Tell apart implemented, deployed
  and seen working.
- **Decisions** the user made, with the reason, and what they turned down, so
  it isn't proposed again.
- **Permissions**: what they approved and exactly how far it goes. An approval
  for one push or message doesn't cover the next.
- **Dead ends**: what was tried and why it failed.
- **Waiting on the user**: open questions.
- **Where to look**: paths, commits, PRs and URLs instead of their contents.
  Copy anything the next session needs out of a temporary directory first,
  next to the handoff, and point there.

No credentials, not even partly: say where they are kept. Mark what you infer
rather than saw.

A durable preference or fact belongs in memory or a CLAUDE.md, not only here:
name it to the user and let them decide.

## 3. Hand over

Reply with two or three lines: what the handoff covers, anything still running
or uncommitted, and this to paste after `/clear` or into a new session in the
same directory, with the real path:

    Read ~/.claude/handoffs/<file> and continue from it.
