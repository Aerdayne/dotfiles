---
name: running-agents-in-panes
description: >-
  Hands a task to a coding agent in its own herdr pane next to the current one, where the user can
  watch it and step in: opens the pane, starts the agent, sends the brief, waits, reads the result
  and closes the pane after review. Use to hand work to another harness (for example Codex from
  Claude Code, or the reverse), or when the user asks for an agent in a pane. Only inside herdr. Not
  for ordinary subagent work, which stays with the harness's own subagents.
---

# Running agents in panes

## When

- Work your own harness can do goes to its own subagents. A pane is for another harness, or for when
  the user wants to watch an agent or work with it.
- The project's agent instructions or the user say which agent gets which tasks, and the flags it
  starts with. If neither does, ask.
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
   when your pane is narrow (`herdr pane layout --pane "$HERDR_PANE_ID"`). The new pane's ID is
   `.result.pane.pane_id` in the JSON reply.
3. Start the agent with a short unique name (lowercase letters, digits and `-`):
   `herdr agent start <name> --kind <kind> --pane <pane id> -- <start flags>`. herdr misses some
   startup dialogs and reports the agent ready anyway, so read the screen
   (`herdr agent read <name> --source visible`). If it shows a dialog instead of the input prompt,
   or the start reports `agent_not_ready`, ask the user what to answer. Tell the user the name, so
   they can find it in the sidebar.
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
