---
name: rex
description: Control Rex sessions, tabs, panes, terminals and connected apps. For Pi peer work, load alongside pi-peer-sessions when the task identifies Rex as the terminal (including REX_BLOCK) and asks to launch or clean up a peer. Otherwise peer coordination needs only pi-peer-sessions.
---

# Rex

Run `rex skill show` for the official guide shipped with the installed version.
Use `rex --help`, command help and `rex api describe` to resolve differences
between the [current docs](https://www.superlogical.com/rex/docs/automate/agent-skill.md)
and the connected server. Use the CLI rather than the server socket or app UI
scripting.

## Choose the target

`REX_BLOCK` identifies the agent's pane, not necessarily the user's focused pane.
Current Rex infers the session from that block and accepts its full ID anywhere
in the CLI a session selector is expected: `-s "$REX_BLOCK"`. Older versions
also set `REX_SESSION`; verify it with `rex whoami --json` if the installed CLI
needs a session ID. If Rex says it can't identify the caller, `whoami` and
`REX_BLOCK` may both point to another pane. Use explicit session and block IDs
from inspected state, or ask which pane the user means.

| User's location | Target |
| --- | --- |
| Here, beside you, or no location | The agent's session and block |
| Focused pane or current tab | Inspect the viewed session; match `active_window_id` to a window's `window_id`, then use its `focused_block_id` |
| Named session, tab or pane | The named resource; it takes precedence over agent location and app focus |
| Outside Rex or stale IDs | `rex whoami --json`, then `rex ls --json`; select the matching session, asking only if ambiguous |

Use full IDs. Rex calls a tab a **window** and a pane a **block**. `rex new`
creates a session; it does not switch the app to it.
The presence of Rex context is not a request to alter terminals, rename sessions
or restart a server.

## Run and inspect work

For command recipes, output capture, process checks and remote/client targeting,
read [references/operations.md](references/operations.md).

Put Rex options before `--` and the program's arguments after it. Set an explicit
cwd and use `--focus=false` for background work. Save the new block/window IDs;
a timeout can leave a successful creation behind, so inspect before retrying.
Capture a terminal before sending input: text goes to its current foreground
program, not necessarily a shell. Do not send input to the agent's own pane.

For an app action, discover the client with `rex client ls` and its actions with
`rex -C CLIENT actions`. Remote Control must already be enabled by the user.
For another host, use its full label or `-S ssh://HOST`, not `REX_SERVER`: an
unreachable `REX_SERVER` can silently fall back to the local machine.

## Local integration and Pi peers

Rex's skill and awareness configuration are Nix-managed here. Use
`rex skill status` to inspect installation; do not run `rex skill setup` or
`rex skill remove` over the managed configuration.

A server restart restores the layout, but a pane may come back as a shell.
Check the [resume records](references/operations.md#check-server-restart-behavior)
before promising that a conversation will return. Never restart a live server
to test this.

For authorized Pi collaboration, follow `pi-peer-sessions`. Its Intercom `spawn`
action opens ordinary Pi beside the caller without taking focus and returns the
Pi session ID and Rex block. With a recorded launch grant, pass `grant` so the
worker claims it. Send the brief to the Pi ID, not the block. Use
Intercom `stop` for a disposable child of this live parent, not `block.close`.
Each worker keeps its normal permissions.

Follow its completion reference for cleanup. `pi --peer-auto-exit` requires
user authorization for a disposable peer. Closing its block is a separate,
consented action after verifying graceful Pi exit and the current occupant;
`idle` or a completion message is not exit.
