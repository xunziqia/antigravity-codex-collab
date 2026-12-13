# Antigravity-Codex-Collab

**English** | [简体中文](./README.zh-CN.md)

No MCP servers, no heavy multi-agent frameworks — just **1 hardened wrapper script (`codex-run`) + 1 on-demand flexible skill (`codex-collab`)** so **Antigravity** and your local **Codex CLI** can collaborate at any stage of a project: design debates, read-only second opinions, independent code reviews, forked debugging, or delegated implementation with independent diff verification.

## One-Line Install

```bash
curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash
```

The installer automatically places both files in their standard locations and runs an environment check:
- Wrapper script: `~/.local/bin/codex-run` (`chmod 755`)
- Global Antigravity skill: `~/.gemini/config/skills/codex-collab/SKILL.md` (auto-discovered, no extra registration needed)

> **Update**: Re-run the same install command above to atomically update in place.
>
> **Install a specific branch, tag, or commit**:
> ```bash
> curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --ref main
> ```

### Other Installation Methods

- **Clone and install locally**:
  ```bash
  git clone https://github.com/xunziqia/antigravity-codex-collab.git
  cd antigravity-codex-collab
  ./install.sh
  ```
- **Ask Antigravity to install it**: Paste this repository URL into Antigravity and say *"Follow the README to install this and verify my environment."*

Verify installation:

```bash
~/.local/bin/codex-run --help
```

---

## Prerequisites

- **Antigravity** installed;
- Local **Codex CLI** installed and logged in (supporting `codex exec`, `resume`, `fork`, and `review`);
- If you want to delegate file edits to Codex, configure non-interactive writes in `~/.codex/config.toml`, for example:
  ```toml
  sandbox_mode = "workspace-write"
  ```
  (Read-only advisor `--read-only` and `--review` work without enabling write permissions.)
- OS: **macOS / Linux** natively; Windows users should run under **WSL**.

---

## How Collaboration Works (On-Demand, No Rigid Script)

`codex-collab` **does not activate unprompted** on ordinary single-agent tasks. It activates only when you ask to collaborate with Codex/GPT, request a Codex review or second opinion, or work in a trusted project whose `GEMINI.md` opts in.

Once activated, collaboration follows this priority order:

1. **Your prompt comes first**: If you already specified how to collaborate (e.g., *"debate this architecture read-only with Codex"*, *"you write, let Codex review"*, *"you plan, Codex implements"*), Antigravity follows it directly.
2. **Trusted project default (`GEMINI.md`)**: If a trusted repo's `GEMINI.md` sets a default collaboration style or model/effort preference and you didn't override it, Antigravity uses it directly.
3. **Unspecified split → ask once up front**: Offers 4 lightweight shortcut presets + custom (and you can switch anytime mid-task):
   - **Dynamic Pairing**: No fixed roles — Antigravity decides when to consult Codex read-only, debate trade-offs, fork investigations, cross-review, or delegate edits;
   - **Architect / Executor**: Antigravity stays read-only for planning and diff review; Codex implements changes;
   - **Author / Reviewer**: Antigravity edits code directly; Codex acts as read-only reviewer (`--review`) and sounding board;
   - **Read-Only Advisor**: Codex never modifies files; used solely for architecture critique, second opinions, and debugging hypotheses;
   - **Custom**: Any ad-hoc split you specify.
4. **Unspecified model & reasoning effort → ask once before the first Codex call**: Recommends inheriting `~/.codex/config.toml` by default while letting you pick `-m <MODEL>` and `-e <EFFORT>` if desired; confirmed settings are reused across follow-up turns in the same task.

### Example Prompts

- *"Let's use `codex-collab` to build this feature."*
- *"Use Codex in read-only advisor mode to critique this architecture design."*
- *"Run an independent Codex review on my uncommitted changes."*
- *"Use Architect/Executor mode with `gpt-6.3-astra` at `high` reasoning effort for this refactor."*

### Per-Project Default Opt-In (Optional)

Add a single line to your repository's root `GEMINI.md`:

```markdown
Enable the `codex-collab` skill by default in this repo (prefer Dynamic Pairing; inherit `~/.codex/config.toml` model and reasoning effort).
```

> **Important**: Never put Antigravity-only orchestration instructions into `AGENTS.md` — Codex CLI reads `AGENTS.md` automatically, which causes role confusion. Keep `AGENTS.md` for shared project facts (stack, conventions, test commands), and put Antigravity collaboration preferences in `GEMINI.md`.

---

## `codex-run` CLI Reference

| Option | Description |
| :--- | :--- |
| `--read-only`, `--ro` | Enforce `-s read-only` (overrides global writable config, blocks privilege-escalating `--codex-arg`), and never overwrites default `last_session_id` |
| `--review` | Run read-only code review (defaults to `--uncommitted`; supports `--codex-arg --base/--commit` or custom instructions), without modifying `last_session_id` |
| `--resume` | Resume the most recent successful writable main session (`last_session_id`) for this project |
| `--session`, `-s <UUID>` | Resume (or combine with `--fork` to branch) a specific session UUID; validates UUID format and never modifies `last_session_id` |
| `--fork` | Fork a new session from shared codebase context (supports `--read-only`) |
| `-m`, `--model <MODEL>` | Override model for this run (defaults to `~/.codex/config.toml`) |
| `-e`, `--effort <LEVEL>` | Override reasoning effort: `none\|minimal\|low\|medium\|high\|xhigh\|max` |
| `-i`, `--image <FILE>` | Attach image(s)/screenshots (repeatable; not supported with `--review`) |
| `-q`, `--quiet` | Suppress streaming stdout; print only the final message and `CODEX_RUN_SUMMARY` while keeping the full log on disk |
| `--codex-arg <ARG>` | Pass additional raw arguments to `codex` (repeatable) |

### Engineering & Safety Guarantees

- **Strict read-only enforcement**: Under `--read-only` / `--review`, blocks `--yolo`, `--dangerously-bypass-*`, `-s`/`-a`, `--trust`, `--worktree`, and `sandbox`/`approval` `-c` overrides.
- **Session isolation**: `last_session_id` is updated atomically only after a successful non-read-only `exec`; read-only consultations, reviews, forks, explicit `--session`, and failed runs never clobber it.
- **Clean signal & process-tree cleanup**: Both quiet and streaming modes trap `SIGINT`/`SIGTERM` immediately and recursively terminate the child process tree (`TERM`, then `KILL` fallback), preventing stale writers after timeouts.
- **Private state isolation**: State and logs are stored with `umask 077` under `${XDG_STATE_HOME:-~/.local/state}/codex-run/<proj_hash>/` without polluting your workspace; `CODEX_RUN_SUMMARY` separates `CODEX_EXIT_CODE` and `LOG_EXIT_CODE`.
- **Compatible with stock macOS Bash 3.2 and Linux**.

---

## Repository Structure

```text
antigravity-codex-collab/
├── README.md                        # English documentation (default)
├── README.zh-CN.md                  # Simplified Chinese documentation
├── LICENSE
├── install.sh                       # Remote one-line / local installer & uninstaller
├── bin/
│   └── codex-run                    # Hardened Codex CLI wrapper script
├── skills/
│   └── codex-collab/
│       └── SKILL.md                 # On-demand flexible Antigravity skill
└── tests/
    └── test_codex_run.sh            # Offline regression, SIGTERM & installer tests
```

## Run Offline Tests

```bash
./tests/test_codex_run.sh
```

## Uninstall

One-line uninstall:

```bash
curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --uninstall
```

Or run `./install.sh --uninstall` from a local clone.

## License

[MIT](LICENSE)
