# Upstream Maintenance Strategy

## Permanent Repository Identity (Non-Negotiable)

This repository (`https://github.com/ofekbenshitrit/hermex-mcp-apps`) is a **public fork** of the official Hermex repository (`https://github.com/uzairansaruzi/hermex`).

- **This repository must remain public.**
- **It must retain its identity as a fork of `uzairansaruzi/hermex`.**
- **Never detach the fork, convert it into an independent repository, or replace it with a separate codebase without explicit maintainer approval.**
- **Never change repository visibility, Git remotes, branch configuration, or rewrite shared history without explicit approval.**

## Remote & Branch Configuration

Verified configuration:

- `origin`: `https://github.com/ofekbenshitrit/hermex-mcp-apps.git` (public fork)
- `upstream`: `https://github.com/uzairansaruzi/hermex.git` (official Hermex)
- **Default branch:** `master` (on both `origin` and `upstream`)

Recommended branching strategy (confirm before creating branches):

- Keep local `master` closely aligned with `upstream/master`.
- Develop MCP Apps work on dedicated feature branches (e.g., `feat/mcp-apps-protocol`, `feat/mcp-apps-webview`) or a clean integration branch rebased/merged regularly against `upstream/master`.

## Syncing with Upstream

1. **Fetch upstream updates (read-only):**
   ```zsh
   git fetch upstream
   ```
2. **Inspect incoming changes before integrating:**
   ```zsh
   git log --oneline HEAD..upstream/master
   git diff --stat HEAD..upstream/master
   ```
3. **Integrate upstream changes** (only after reviewing impact and obtaining approval if rebasing/rewriting history):
   - Prefer clean merges or rebases of isolated feature branches onto `upstream/master`.
   - When upstream changes conflict with custom MCP Apps code, **investigate and explain the implications first** before choosing a resolution. Never assume custom MCP Apps code takes priority over official upstream changes.

## Minimizing Divergence

- Place all new MCP Apps code in `HermesMobile/Features/MCPApps/` and its tests in `HermesMobileTests/MCPApp*Tests.swift`.
- Avoid modifying existing Hermex files unless strictly necessary.
- Keep a running inventory below of every modified upstream file and why it was touched.

### Modified Upstream Files Inventory

| File | Reason for Modification | Conflict Risk |
| --- | --- | --- |
| `AGENTS.md` | Added the fork notice at the end, pointing to this document and listing the fork rules | Very low |
| `HermesMobile.xcodeproj/project.pbxproj` | Registers the `MCPApps` sources (app target) and the two MCP Apps test files (test target). Classic project file entries, so later upstream project edits can conflict | Medium |

*(Update this table whenever an existing upstream file is modified.)*

## Post-Sync Verification Checklist

After syncing with `upstream/master`:

1. Verify `git remote -v` still shows `origin` (`ofekbenshitrit/hermex-mcp-apps`) and `upstream` (`uzairansaruzi/hermex`).
2. Run affected tests and MCP Apps tests via `scripts/test-sim <udid> --only HermesMobileTests/<TestClass>`.
3. Verify `ci/check_comments.py` and `ci/check_test_waits.py` pass on all custom Swift files.
4. Check `HERMES_AGENT_TESTED_SHA` to see if upstream advanced the pinned Hermes Agent version (and whether upstream Hermes Agent added MCP Apps support).
