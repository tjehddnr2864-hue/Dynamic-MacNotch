# Agent rules — Dynamic MacNotch

Shared by every coding agent that works on this repo (Antigravity, Claude Code). Read this file first, then `docs/ARCHITECTURE.md` (folder map, how to add a setting, page or Live Activity, settings screen rules, wording table).

macOS notch app: Swift, SwiftUI + AppKit, SwiftPM, no Xcode project.

## 1. Where you work

- This repo is shared by two agents at the same time. Work **only inside the worktree you were opened in** (branch `antigravity/*`). Never edit the main checkout, never check out another branch inside your worktree.
- Commit to your own branch with small, English commit messages. The maintainer (Claude Code) reviews and merges. If you need `main`'s latest changes, run `git merge main` on your branch; never rebase or force-push.
- Touch only the files your task needs. If two tasks need the same file, stop and say so instead of editing it.

## 2. Never do these (maintainer only)

- `git push`, tags, GitHub releases, `gh` write commands, version or build-number changes (`Info.plist`, `CFBundleVersion`).
- `scripts/build.sh --install`, `--zip` or any run that replaces `/Applications/Dynamic MacNotch.app`. Build with `--dev` only.
- Deleting or renaming branches, worktrees, or other agents' files; `git reset --hard`, `git clean`, `rm -rf` on directories you did not create.
- Reading or writing the keychain, tokens, cookies or credential files of any service. Do not add code that reads session cookies, OAuth sessions or stored credentials (zero lines).
- Changing the user's real data: saved chats, memos, screenshots, `~/Library/Application Support/Dynamic MacNotch`. Tests use temporary data only. Do not overwrite the clipboard or cover the screen with test windows.
- Mentioning private branches, private notes or private feature names anywhere in this public repo (code, comments, docs, commit messages). If you do not know a name, do not guess it.

## 3. Code rules

- `@State` is not available as a macro in this toolchain: write `private let x = State(initialValue: …)` and use `x.wrappedValue` / `x.projectedValue`.
- All user-facing text goes through `T("한국어", "English")`; follow the wording table in `docs/ARCHITECTURE.md`.
- Settings: declare with `@Setting` in `Settings/AppSettings.swift`. Never rename existing keys or raw values; never remove old values from a `Choices` list.
- Settings screen: follow "설정 화면 규칙" in `docs/ARCHITECTURE.md` (components only, no raw `Picker`/`Slider`/`Stepper`; row name ≤ 14 Korean characters, `detail:`/`footer:` ≤ 60, longer text in `more:`). A new page needs a `SettingsPage` case + `title` + `summary` + `symbol` (add the symbol to the frozen table in `SettingsProbe`; never change existing symbols) in one `SettingsGroup`, wrapped in `SettingsForm { }`. Rows with a literal `T(...)` title are indexed automatically; rows with runtime titles go in `SettingsIndex.manual`, settings with no row in `SettingsIndex.internalKeys`. `Settings/SettingsIndex+Generated.swift` is generated; never edit it by hand.
- Do not add dependencies, network calls, analytics or background timers without being asked. Anything that stays running must be cancelled when its feature is turned off.
- No secrets, personal paths or e-mail addresses in code, docs or commits. The commit author is already set to the project's noreply address; do not change git config.

## 4. Build and check

```bash
scripts/build.sh --dev          # dev build into build/ (adds -DDEV; dev commands via scripts/notchctl)
```

After changing code, run all six probes against the dev build's executable and require 0 failures: `--display-probe`, `--settings-probe`, `--monitor-probe`, `--tray-probe`, `--agent-probe`, `--translate-probe`. `scripts/check-settings-ui.sh` runs on every build.

- Open a dev build only with `--dev-run`; without it the build opens the installed app instead.
- Temporary settings for a test: pass them as launch arguments (`-key value`). If you must change saved settings, export them first and restore them afterwards.
- After every test, confirm the running notch app is the installed one: `pgrep -fl "MacOS/DynamicMacNotch$"` shows `/Applications/...`, not `build/`.
- Never open the AI chat settings in a dev build when an API-key service has a saved key (it opens a keychain prompt).

## 5. Handing back

Finish each task with: the branch and commit hash, the list of changed files, build and probe results (pass/fail counts), and anything you could not verify. Do not claim a check passed unless you ran it.
