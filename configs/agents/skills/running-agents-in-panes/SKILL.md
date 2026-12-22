---
name: running-agents-in-panes
description: >-
  Gives a coding agent its own herdr pane next to the current one, where the user can watch it and
  step in, like a thread of its own on this machine. Use for a handover (a fresh session takes over
  this work), for a big separate piece of work the user will want to follow (a whole PR, a long
  investigation), to hand work to another harness (for example Codex from Claude Code, or the
  reverse), or when the user asks for an agent in a pane or tab. Only inside herdr. Not for internal
  work such as searches, checks, reviews and parallel slices, which stays with the harness's own
  subagents.
---

# Running agents in panes

## When

- Most delegation is internal work: searches, checks, reviews, parallel slices of one task. It goes to
  your own subagents, and the user doesn't need to see it.
- Open a pane for a handover, for a big separate piece of work with its own result, for another
  harness, or when the user asks. You don't need to ask first: say in one line what the pane does.
  This replaces the rule in herdr's own guide to use herdr only when the user mentions it.
- Users often call a pane a tab.
- The project's agent instructions or the user say which agent gets which tasks, and the flags it
  starts with. If neither does, use your own harness with its default settings, and ask before
  choosing another harness.
- Only inside herdr: check `test "${HERDR_ENV:-}" = 1` first. Outside herdr, say so, and use your own
  subagents or ask the user.
- The installed `herdr` is the authority on syntax: `herdr agent` and `herdr pane` print their
  commands, and `herdr --skill` prints herdr's full guide.

## Steps

1. Write the brief to a file outside the repository, as the global AGENTS.md says for subagent
   briefs: self-contained, with the worktree, the rules that apply, the forbidden operations
   (commits, pushes, stashes and branch changes included), what done means, and the reply you want:
   the files changed, the checks run and their results, and open questions. Its last instruction
   sets the reply's last line, for example `END OF CODEX-PARSER REPORT`. Since the prompt only
   points to the file, that line appears on screen only when the agent writes it.
2. Open a pane next to yours in the work's folder, keeping the user's focus where it is:
   `herdr pane split --current --direction right --cwd <worktree> --no-focus`. Split `down` instead
   when your pane is under about 160 columns wide (`herdr pane layout --pane "$HERDR_PANE_ID"`). The
   new pane's ID is `.result.pane.pane_id` in the JSON reply. Label it with the task, so the user can
   find it: `herdr pane rename <pane id> <label>`. An agent that edits a repository you are editing
   too gets its own worktree. The folder also decides the account: the `claude` and `codex` shell
   functions follow the repository's git account, and one never used on this machine asks for a
   sign-in. In that case start in your own session's folder and name the worktree in the brief.
3. Start the agent with a short unique name (lowercase letters, digits and `-`):
   `herdr agent start <name> --kind <kind> --pane <pane id> -- <start flags>`. herdr misses some
   startup dialogs and reports the agent ready anyway, so read the screen
   (`herdr agent read <name> --source visible`). If it shows a dialog instead of the input prompt,
   or the start reports `agent_not_ready`, ask the user what to answer. Claude Code asks whether to
   trust a folder it hasn't been used in, and asks every time in the home folder; Codex asks about
   updates. Tell the user the pane's label.
4. Send a prompt that points to the brief, and wait:
   `herdr agent prompt <name> "Read <brief file> and follow it." --wait --timeout <ms>`. Run it as
   a background command if your harness reports when one finishes; otherwise keep the timeout within
   your command limit. A timeout doesn't mean the prompt was lost: never send it twice.
5. herdr can report `done` before the agent has finished, so also wait for the reply's last line:
   `herdr pane wait-output <pane id> --match "<last line>" --source recent-unwrapped --lines 400
   --timeout <ms>`. If a wait reports `blocked`, or times out and `herdr agent get <name>` shows
   `blocked`, the agent asks a question or wants an approval: read it and ask the user; never answer
   it for them. Then read the reply: `herdr agent read <name> --source recent-unwrapped --lines 200`.
6. Review the work yourself: the diff, the checks, and the project's review process. Send fixes to
   the same agent, which keeps its context, the same way: a new brief file with a new last line,
   such as `END OF CODEX-PARSER REPORT 2`.
7. Close the pane when the work is accepted, or when the user asks: `herdr pane close <pane id>`.
   Close only panes you opened.

## Handover

The new session takes over and the user continues there, so don't wait for it, review it or close it.

1. Write the handover file where the project keeps its notes, else outside the repository: the goal, the
   user's decisions word for word, what is done and how it was checked, what is still running (threads,
   jobs, PRs), open questions and the next step.
2. Open the pane and start the agent as in steps 2 and 3 above.
3. `herdr agent prompt <name> "Read <handover file>. You take over this work."`, then check that it
   started: `herdr agent wait <name> --until working --timeout 15000`.
4. Tell the user the label, and stop working on it: two sessions must not change the same files.
