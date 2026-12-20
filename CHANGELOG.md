# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed
- `gap-organize-claude` supports child tags (`[Parent/Child] - topic`): it reads the "Filhos" and "Desempate" blocks of project descriptions (`projectGuide()`), validates title tags (`parseTitle()`, `pending()` now reports `badTag`), uses the tag as the sidebar section name, keeps conversations filed in "Arquivo", and asks the user whenever two destinations fit.

### Added
- `gap-organize-claude` skill: files claude.ai conversations into projects (guided by project descriptions), into the matching sidebar section and renames them `<project> - <topic>`, using an injected browser script (`scripts/claude-org.js`) with a backup, an approved plan and undo helpers. Pinned conversations stay pinned; nothing is deleted.
- Demo GIF of a `review-hub` session in both READMEs (`docs/assets/demo.gif`).

### Changed
- `review-hub` migrated to the `mcp` 2.x SDK: `FastMCP` became `MCPServer` (`mcp.server.mcpserver`), and `mcp` is pinned to `2.3.0` in `pyproject.toml` and `requirements.txt`. Existing installs must reinstall the requirements. Tool names, arguments and outputs are unchanged.
- `review-hub` tests call the tools through an in-memory MCP `Client`, exercising the full protocol instead of the server object directly.
- `Setup-Environment.ps1` checks for `mcp.server.mcpserver`, so it warns when the selected interpreter still has `mcp` 1.x.
- Installation docs create a virtual environment in `mcp/review-hub/.venv`, and `Setup-Environment.ps1` prefers its Python for `review-hub`, warning when the selected interpreter lacks the `mcp` package.
- README documents that `Setup-Environment.ps1` rewrites `~/.claude/CLAUDE.md`, so existing instructions belong in an overlay.
- `Setup-Environment.ps1` no longer touches legacy `gustavo-*` skills by default; pass `-RemoveLegacyGustavoSkills $true` to retire them.
- `gap-commit`, `gap-pr` and the commit reference of `gap-fluxo` handle two network scenarios in Git commands: they keep the proxy environment variables when the proxy comes from them, and bypass the proxy only when it comes from the Git configuration.

### Removed
- `review-hub` MCP server (`mcp/review-hub/`), with its storage format page and JSON Schema (`docs/`), demo GIF, sample thread, CI job and registration in `Setup-Environment.ps1` and `adapters/`. Agent debates in `rules/AGENTS.md` use files on disk only. The last version that ships the server is in the `deprecated` branch.
- `Setup-Environment.ps1` does not unregister existing installs: run `claude mcp remove --scope user review-hub` and delete the `review-hub` entry from `~/.gemini/config/mcp_config.json`.

### Fixed
- `Setup-Environment.ps1` escapes spaces (`\ `) in the `@import` of `rules/AGENTS.md` it writes to `~/.claude/CLAUDE.md`; Claude Code ends an import path at the first space, so the rules were silently not loaded when the clone lived in a folder with spaces in its path.
- `Setup-Environment.ps1` registers `review-hub` in the root `mcpServers` of `~/.claude.json`; it used to insert it into the first project-scoped `mcpServers`, making the server available in a single folder only.
- `Setup-Environment.ps1` registers `review-hub` when `~/.gemini/config/mcp_config.json` exists but is empty.
- `Setup-Environment.ps1` moves legacy `gustavo-*` skill folders to `skills-legacy-backup/<timestamp>` instead of deleting them permanently.

## [0.1.0] - 2026-11-24

First public-ready release.

### Added
- Universal agent rules (`rules/AGENTS.md`) and 12 `gap-*` skills for Claude Code and Google Antigravity.
- `review-hub` MCP server (FastMCP) for multi-agent code review threads.
- Windows bootstrap (`Setup-Environment.ps1`), workspace linking (`Link-WorkspaceAgents.ps1`) and configuration templates in `adapters/`.
- `review-hub`: `pyproject.toml`, `review-hub` console script and a pytest suite (creation, listing, replies, corrupted files, concurrent threads and processes, MCP round trip).
- `REVIEW_HUB_STORAGE` environment variable to choose the thread file.
- CI on GitHub Actions: ruff and pytest (Ubuntu and Windows), PSScriptAnalyzer, the repository scanner with example patterns and gitleaks.
- Storage format docs with a JSON Schema, and a fictional end-to-end example in `examples/`.
- MIT license.

### Changed
- `review-hub` allocates ids with `max(id) + 1`, writes atomically under a cross-process file lock and stores UTC timestamps.
- `Test-SensitiveData.ps1` reads organization-specific patterns from a local file outside the repository, never prints matched values and detects literals split by string concatenation.
- The `pre-commit` hook checks the author e-mail against the local patterns and works with `pwsh` or `powershell.exe`.

### Fixed
- `review-hub` no longer resets the thread silently when the JSON file is corrupted; it raises an error and leaves the file untouched.
- `mcp` is pinned to `1.30.0`: the previous `mcp>=1.0.0` installed 2.x, where `FastMCP` was renamed, breaking fresh installs.

[Unreleased]: https://github.com/Gustavo-Piccoli/Gap.AI-Toolkit/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/Gustavo-Piccoli/Gap.AI-Toolkit/releases/tag/v0.1.0
