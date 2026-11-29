# Dynamic MacNotch

@AGENTS.md

Claude Code additions (the shared rules above also bind Antigravity; the items below do not, because only Claude Code builds and releases):

- Worktree: the second agent works in `../DynamicMacNotch-antigravity` on branch `antigravity/work`. Review its commits with `git log main..antigravity/work` and `git diff main...antigravity/work`, merge into `main` yourself, then `git merge main` in that worktree so it starts from the latest code.
- Releases, tags, pushes and `--install` are done only from this checkout, only when the user asks.
- Versioning: if no version is named for a release, raise the last digit by 1; after x.y.9 comes x.(y+1).0 (1.4.9 → 1.5.0). Also raise `CFBundleVersion` by 1.
- Before every release, run memory, CPU and leak tests on the release build and put the results in the release notes (both languages).
