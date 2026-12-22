---
summary: "RepoBar CLI command reference."
read_when:
  - Using or documenting RepoBar CLI commands
  - Updating CLI flags or output
  - Debugging CLI auth/token storage
---

# RepoBar CLI

Binary name: `repobar`

## Goal: feature parity with the macOS app

The CLI covers the data surfaces shown in the menubar and repo submenus, plus
the local actions and settings that can be scripted.

## Auth Storage

By default, release CLI/app auth uses the macOS Keychain. SwiftPM debug CLI builds use the same file-backed debug store as the debug app, so local `.build/debug/repobarcli` commands and tests do not prompt for Keychain access. For installed release builds, set `REPOBAR_TOKEN_STORE=file` when you explicitly want the file-backed debug store:

```sh
REPOBAR_TOKEN_STORE=file repobar status
```

The file store lives under `~/Library/Application Support/RepoBar/DebugAuth`. See `docs/auth-storage.md` for the exact precedence and release rules.

## Version and help

- `repobar --version` prints `repobar <version>` and exits without checking login or contacting GitHub. The version is embedded at build time.
- `repobar help`
- `repobar <command> --help`

Use `--` before literal text that looks like an option, for example `repobar reference-translate --json -- --help`.

## Output options

- `--json` / `--json-output` / `-j`: JSON output.
- `--plain`: plain table (no links, no colors, no URLs).
- `--no-color`: disable color output.

Fatal command errors are written to stderr and exit with status 1, keeping stdout available for command data, including JSON output.

Long options with values accept either `--option value` or `--option=value`, including values that start with a dash when attached with `=`.

## Commands

### Implemented

- `repos` (default): list repositories by activity/PRs/issues/stars.
  - Flags: `--limit`, `--age`, `--release`, `--event`, `--forks`, `--archived`,
    `--scope` (all|pinned|hidden), `--filter` (all|work|issues|prs), `--owner`,
    `--mine`,
    `--pinned-only`, `--only-with` (work|issues|prs), `--sort` (activity|issues|prs|stars|repo|event).
- `repo <owner/name>`: repository summary.
  - Flags: `--traffic`, `--heatmap`, `--release`.
- `issues <owner/name>`: list open issues (recently updated).
  - Flags: `--limit`.
- `pulls <owner/name>`: list open pull requests (recently updated).
  - Flags: `--limit`.
- `releases <owner/name>`: recent releases.
  - Flags: `--limit`.
- `ci <owner/name>`: workflow runs / CI runs.
  - Flags: `--limit`.
  - The table shows `workflow · run title` when the workflow name differs from the run title. JSON includes an optional `workflowName` field in that case and omits it otherwise.
- `discussions <owner/name>`: recent discussions.
  - Flags: `--limit`.
- `tags <owner/name>`: recent tags.
  - Flags: `--limit`.
- `branches <owner/name>`: recent branches.
  - Flags: `--limit`.
- `contributors <owner/name>`: top contributors.
  - Flags: `--limit`.
- `commits [<owner/name>|<login>]`: recent commits (repo or global).
  - Flags: `--limit`, `--scope` (all|my), `--login`.
- `activity [<owner/name>|<login>]`: recent activity (repo or global).
  - Flags: `--limit`, `--scope` (all|my), `--login`, `--include-repos`.
  - `--include-repos` merges cached repository activity, matching the profile submenu.
- `local`: scan local project folder for git repos.
  - Flags: `--root`, `--depth`, `--sync`, `--limit`.
- `local sync <path|owner/name>`: fast-forward local repo (fetch/rebase/push).
- `local rebase <path|owner/name>`: rebase local repo.
- `local reset <path|owner/name>`: hard reset local repo.
  - Flags: `--yes` (skip confirmation).
- `local branches <path|owner/name>`: list local branches.
- `worktrees <path|owner/name>`: list local worktrees.
- `open finder <path|owner/name>`: open in Finder.
- `open terminal <path|owner/name>`: open in Terminal (respects preferred terminal setting).
- `checkout <owner/name>`: clone repo into Local Projects root.
  - Flags: `--root`, `--destination`, `--open`.
- `refresh`: refresh pinned repositories using current settings.
- `contributions`: fetch contribution heatmap for a user.
  - Flags: `--login`.
- `changelog [path]`: parse a changelog and summarize entries.
  - Defaults to `CHANGELOG.md`, then `CHANGELOG` in the git root or current directory.
  - Flags: `--release`, `--json`, `--plain`, `--no-color`.
- `markdown <path>`: render markdown to ANSI text.
  - Flags: `--width`, `--no-wrap`, `--plain`, `--no-color`.
- `reference-translate <text...>`: translate copied text into GitHub references; accepts quoted text or multiple words, with `--json` for structured output.
- `pin <owner/name>` / `unpin <owner/name>`: manage pinned repos.
- `hide <owner/name>` / `show <owner/name>`: manage hidden repos.
- `archives list`: list configured GitHub backup archive sources.
- `archives status [name]`: show path/readiness diagnostics, import metadata, and row counts for all archive sources or one source.
- `archives validate [name]`: fail if archive source configuration is invalid.
- `archives update <name>`: pull the configured Git snapshot when a remote is set and import the Discrawl-style `manifest.json`/JSONL tables into the configured SQLite database.
- `archives add <name>`: add a RepoBar-owned GitHub backup archive source.
  - Flags: `--repo` (local Git snapshot path), `--remote` (Git remote URL),
    `--branch` (default `main`), `--db` (imported SQLite path).
- `archives remove <name>`: remove an archive source from RepoBar settings.
- `archives enable <name>` / `archives disable <name>`: toggle an archive source.
- `cache status`: show persistent REST and GraphQL cache diagnostics.
  - Flags: `--limit` (recent response rows to include).
- `rate-limits` / `cache rate-limits`: show observed and active GitHub rate-limit state from the persistent cache.
  - Flags: `--limit` (recent response rows to inspect).
- `cache clear`: clear persistent REST responses, GraphQL responses, and rate-limit rows.
- `settings show`: print current settings.
- `settings set <key> <value>`: update settings (refresh interval, display limit, heatmap, local settings).
- `login`: browser OAuth login.
  - Flags: `--host`, `--client-id`, `--client-secret`, `--loopback-port`, `--label`.
  - On success the CLI fetches `GET /user` to identify the signed-in account, persists tokens under the account-scoped Keychain/file keys, and appends the account to `accounts`.
- `logout`: clear stored credentials.
  - With no flags, logs out of the active account. Choose either `--account <id|user@host>` for one account or `--all` for every configured account.
- `status`: show login state.
  - Flags: `--account <id|user@host>` (defaults to the active account).
- `import-gh-token`: import an SSO-enabled token from the GitHub CLI.
  - Flags: `--host`, `--label`.
- `accounts list`: list configured accounts (active account marked with `*`).
- `accounts use <id|user@host>`: set the active account. An explicit identifier is required.
- `accounts remove <id|user@host>`: clear stored credentials and remove the named account. An explicit identifier is required.
### Output standards
- All list commands support: `--limit`, `--json`, `--plain`, `--no-color`.
- List items include URLs when `--plain` is not set (link-enabled terminals).

### Settings keys
The CLI shares the app’s preferences whether invoked through the installed symlink or directly inside `RepoBar.app`.

`settings set` accepts these keys:

- `refresh-interval` (1m|2m|5m|15m)
- `repo-limit` (integer)
- `show-forks` (true|false)
- `show-archived` (true|false)
- `menu-sort` (activity|issues|prs|stars|repo|event)
- `menu-filter` (all|pinned|local|work)
- `show-contribution-header` (true|false)
- `show-rate-limit-meter` (true|false)
- `card-density` (comfortable|compact)
- `accent-tone` (system|github-green)
- `color-scheme` (light|dark|system)
- `activity-scope` (all|my)
- `heatmap-display` (inline|submenu)
- `heatmap-span` (1m|3m|6m|12m)
- `local-root` (path)
- `local-auto-sync` (true|false)
- `local-fetch-interval` (1m|2m|5m|15m)
- `local-worktree-folder` (string)
- `local-preferred-terminal` (string)
- `local-ghostty-mode` (tab|new-window)
- `local-show-dirty-files` (true|false)
- `ai-summaries` (true|false)
- `ai-summary-model` (gpt-5.5|gpt-5.4|gpt-5.4-mini; used with the `openai` provider)
- `ai-summary-provider` (openai|openai-compatible)
- `ai-summary-base-url` (HTTPS URL of a Responses-compatible server; for example `https://gateway.example/v1`)
- `ai-summary-compatible-model` (model id sent to the `openai-compatible` provider)
- `launch-at-login` (true|false)


### Responses-compatible summaries

Choose `ai-summary-provider openai-compatible`, set an HTTPS base URL (for example `https://gateway.example/v1`) and a nonempty `ai-summary-compatible-model`, then save that provider's key in Settings → Advanced → AI Summaries. The server must implement `POST {base}/responses`; Chat Completions-only servers are not supported. URLs containing credentials, queries or fragments are rejected, including HTTP loopback URLs. Redirects are refused.

Compatible credentials use their own Keychain entry, bound to the normalized base URL. Changing the base URL requires saving a key for that destination. RepoBar never substitutes an OpenAI key or falls back to OpenAI when compatible settings are invalid. Compatible requests omit the OpenAI-only reasoning option. The original OpenAI model list and credentials keep their existing behavior.
