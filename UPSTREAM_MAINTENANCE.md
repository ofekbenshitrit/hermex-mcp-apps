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

- `master` is the fork's product line. It carries the fork's work and takes `upstream/master` in by merge; it is not a mirror, so `git diff upstream/master..master` is the fork's delta.
- Cut a short branch per piece of work off `master`, merge it back into `master`, and delete the branch name. One branch per concern keeps a sync conflict to a single hunk.
- One live branch plus `master` — earlier fork work that has been merged is history, not a branch to keep.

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
3. **Integrate upstream changes on `master`, which is the fork's line:**
   ```zsh
   git switch master
   git merge upstream/master --no-edit
   git push origin master
   ```
   - Resolve conflicts as unions: upstream's new arguments and the fork's line both stay.
   - When upstream changes conflict with custom MCP Apps code, **investigate and explain the implications first** before choosing a resolution. Never assume custom MCP Apps code takes priority over official upstream changes.
   - Run the gates that work without Xcode (`python3 ci/check_comments.py`, `python3 ci/check_test_waits.py`) and grep for a surviving `<<<<<<<` before pushing, then compile on a Mac.

## Minimizing Divergence

- Place all new MCP Apps code in `HermesMobile/Features/MCPApps/` and its tests in `HermesMobileTests/MCPApp*Tests.swift`.
- Avoid modifying existing Hermex files unless strictly necessary.
- Keep a running inventory below of every modified upstream file and why it was touched.

### Modified Upstream Files Inventory

| File | Reason for Modification | Conflict Risk |
| --- | --- | --- |
| `AGENTS.md` | Added the fork notice at the end, pointing to this document and listing the fork rules | Very low |
| `HermesMobile.xcodeproj/project.pbxproj` | Registers the `MCPApps` sources (app target) and the two MCP Apps test files (test target). Classic project file entries, so later upstream project edits can conflict | Medium |
| `HermesMobile/Features/Chat/ChatView.swift` | Stores the `HermesSessionChat` it was handed and installs the MCP Apps backend once in its own `body`, so no screen has to decorate a `ChatView` call site | Low — the install is one line in `body`; the rest of the file is upstream's |
| `HermesMobile/ContentView.swift`, `Features/Bots/BotsInboxView.swift`, `Features/SessionList/HermesSessionListView.swift`, `Features/Settings/ArchivedSessionsView.swift` | No fork delta left: their `ChatView` call sites are byte-for-byte upstream again now that the backend installs itself | None |
| `HermesMobile/Config/AppTheme.swift`, `Features/Chat/MessageBubbleView.swift`, `docs/adr/0053-right-to-left-chat-layout.md` | Per-message writing direction (`ChatTranscriptDisplaySettings.messageLayoutDirection`), applied inside the message subtree | Low |
| `HermesMobile/Push/PushEnvironment.swift`, `docs/adr/0126-push-device-registration.md` | The push allowlist (`PushBundleIdentifier.supported`) gained the fork's App ID, without which every push step stops at "This build can't receive push notifications" | Low — one string in a set literal |
| `Features/Onboarding/OnboardingWelcomePage.swift`, `Features/Onboarding/OnboardingComponents.swift` | Kuro icon hero on the welcome page, plus the `Color.onboardingKuro` token it uses | Low |
| `Config/BranchTestFlight.xcconfig`, `Features/Settings/AppIconSettingsSection.swift`, `Config/AppIconChoice.swift`, `HermesMobileApp.swift`, `Resources/Localizable.xcstrings`, `Resources/AppIcon.icon/`, `Assets.xcassets/HermesAppIcon.imageset/` | Kuro app identity: display name, default icon choice, and the string-catalog key for it | Medium for the catalogs — commit new keys only |

*(Update this table whenever an existing upstream file is modified.)*

## Post-Sync Verification Checklist

After syncing with `upstream/master`:

1. Verify `git remote -v` still shows `origin` (`ofekbenshitrit/hermex-mcp-apps`) and `upstream` (`uzairansaruzi/hermex`).
2. Run affected tests and MCP Apps tests via `scripts/test-sim <udid> --only HermesMobileTests/<TestClass>`.
3. Verify `ci/check_comments.py` and `ci/check_test_waits.py` pass on all custom Swift files.
4. Check `HERMES_AGENT_TESTED_SHA` to see if upstream advanced the pinned Hermes Agent version (and whether upstream Hermes Agent added MCP Apps support).
