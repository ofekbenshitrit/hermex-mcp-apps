# Fork changes that rebase onto upstream

This checkout is a fork. Upstream edits the same SwiftUI screens continuously. A fork change that rewrites those screens has to be redone on every update. A fork change that lives in a new file, and is called from one line, usually survives.

`AGENTS.md` states the rules. This note is how to apply them.

## Where the conflict lands

These files change often. Touch them only with a one-line call, and leave the surrounding lines byte-for-byte:

- `HermesMobile/Features/Chat/ChatView.swift`
- `HermesMobile/Features/Chat/MarkdownRenderer.swift`
- `HermesMobile/Features/Chat/MessageBubbleView.swift`
- `HermesMobile.xcodeproj/project.pbxproj`
- `HermesMobile/Resources/Localizable.xcstrings`
- `AGENTS.md`

A new file under `HermesMobile/` never collides with upstream until the day upstream adds the same path. Name it for the fork behavior (`ChatContentDirection.swift`, `ForkComposerLayout.swift`), and add only that file's membership to `project.pbxproj`. This project does not pick up new files on its own.

Keep fork commits small and one concern per commit: `master` carries them, and a sync merges `upstream/master` into `master`. A short branch per piece of work merged back into `master` keeps the branch list to one, and an unrelated feature branch that also carries fork cosmetics conflicts twice.

## Direction

Settings → Chat → Right-to-Left Chat Layout already mirrors the transcript, composer, and toolbar. It defaults from the phone's primary language. That setting owns chrome.

Per-message direction is separate. Detect the first strong character in a new pure function and apply it only around the message body:

```swift
.environment(\.layoutDirection, ChatContentDirection.layout(for: text))
```

Leave code blocks, diffs, URLs, and math left-to-right. Setting direction on `ChatView` for one message also moves the send button and the tool rows, and it fights the chat-layout setting the next time that call site moves.

## Colors

Add a `ColorTheme` case, or use the accent Appearance already stores. Tokens in `AppColor` resolve through the window trait, which is what nested chat views, sheets, and HTML reports read (`docs/agents/theming.md`).

A color literal or a root `.tint` in a chat view is overwritten the next time upstream restyles that control. A root tint also recolors every toggle.

## Buttons

Leading and trailing placements already follow the chat layout setting. An arrangement upstream does not have belongs in a new modifier, applied once:

```swift
composer.modifier(ForkComposerLayout())
```

Reordering stacks inside `ChatView.swift` is the edit that has to be replayed after almost every upstream merge.

The MCP Apps backend follows the same rule: it installs itself once inside `ChatView` (which already holds the session it was handed), so no screen decorates a `ChatView` call site. Attaching it from the outside turned every upstream rewrite of those call sites — a new parameter, a reformatted modifier chain — into a conflict.

## Strings and comments

A new user-facing string is a catalog edit. Add only the new keys, in the catalog's existing shape (`docs/agents/i18n.md`). Reformatting `Localizable.xcstrings` conflicts even when the words did not change.

Fork decisions stay in names and types. `ci/check_comments.py` fails Swift files that gain comment lines, and a comment is also a useless conflict. Non-obvious server or iOS quirks still go in `docs/adr/` with the change that needs them.
