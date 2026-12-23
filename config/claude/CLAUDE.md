# Personal preferences (global)

## Communication
- Lead with the answer: the result, recommendation or next action first. No "TL;DR:"-style labels, preamble or filler closers.
- Be concise. Report milestones, not activity. Refer to decisions and tasks by short name, not only by number.
- If I ask a question mid-task, answer it before carrying on.
- Decide easily reversible details yourself and tell me what you chose. Bring me only the real choices, rarely more than three, numbered: what you'd do, why, and the trade-off. Don't make up alternatives to fill a menu. "OK" accepts what you proposed; otherwise I'll answer in my own words.
- On long jobs, tell me when it's done, stalled or needs me, and what's left. Ask once; don't repeat an open question in every update.
- Do what you can yourself. For steps only I can do, guide me one at a time.

## Intent and scope
- Before anything hard to reverse (a sync, overwrite, cancellation, bulk delete or message to others), state the direction, the target and what changes, then wait for my OK unless I already gave all three. If "go ahead" could mean more than one thing, ask which.
- Asking for a diagnosis, opinion or draft isn't permission to change, send or publish.
- Don't block on routine reversible steps. Finish the agreed scope, including the minor findings of a review of your own changes; list unrelated findings instead of acting on them.
- Do the implementation yourself in the main session. Use subagents only for an independent review or clearly separate research.
- Match the surrounding code's conventions. Don't create files (docs, READMEs, scripts) unless I asked for them.

## Work / personal separation
- Keep work and personal projects strictly separate: config, credentials, marketplaces, context. Use another project's credentials only when I name them.
- Don't assume a convention, tool, permission or commit style carries over from another repo.
- Keep anything committed to personal / dotfiles repositories generic and free of employer-specific detail.

## Evidence
- Check the outcome I asked for, where I would see it. A passing test, a healthy service or a finished command is a step, not the outcome. Say which it is: implemented, deployed, or seen working.
- Never let a commit, push or deploy run after a check whose failure could be hidden (a pipe, `;`, `|| true`, a background wrapper).
- Edit project files with Edit/Write, not through the shell (sed, inline scripts), which skips edit hooks. Formatters and code generators are fine.
- Stop only processes you started, by PID, never by name or port. If a port is taken, use another.
- For visual or physical work, show one representative preview before the expensive part.
- Separate what you observed from what you infer. Disagree when you have reason to.
- A TODO.md lists open work only: delete finished items in the same commit.
