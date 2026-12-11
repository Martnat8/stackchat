- Use `rg` for searches; do not invoke `ripgrep` or `grep`.

- [WoW: Forever client-generated API reference](https://github.com/Atraeau/WoW-Addons/tree/main/docs)
- [WoW: Forever `C_ChatInfo` functions](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Guild-Social-Chat/C_ChatInfo.md#functions)
- [WoW: Forever `C_ChatInfo.SendChatMessage`](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Guild-Social-Chat/C_ChatInfo.md#c_chatinfosendchatmessage)
- [WoW: Forever chat and channel events](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Guild-Social-Chat/C_ChatInfo.md#events)
- [WoW: Forever UI widgets and frames API](https://github.com/Atraeau/WoW-Addons/tree/main/docs/api/UI-Widgets-Frames)
- [WoW: Forever `C_Secrets` API](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/System-Config/C_Secrets.md)
- [Warcraft Wiki: Widget API (frames, edit boxes, and scrolling message frames)](https://warcraft.wiki.gg/wiki/Widget_API)
- [Warcraft Wiki: Chat frame message filters](https://warcraft.wiki.gg/wiki/API_ChatFrame_AddMessageEventFilter)
- [Warcraft Wiki: Chat types and colors](https://warcraft.wiki.gg/wiki/ChatTypeInfo)

## Development and validation

- StackChat targets WoW: Forever interface `16001` and Lua 5.1. Use `nix develop` for Node.js 22, Lua 5.1, Git, Actionlint, and ShellCheck. Local checks are not a substitute for in-game testing.
- Run `node --test scripts/*.test.mjs`, `node scripts/check-version.mjs`, `lua tests/chat-visibility.lua`, `find StackChat tests -name '*.lua' -exec luac -p {} +`, `actionlint`, and `shellcheck scripts/check-changelog.sh .githooks/pre-commit` as appropriate. Set `TAG=vVERSION` when checking a release tag. Test the release helper only in disposable Git repositories.
- Optional pre-commit hook: with the user's permission, enable it using `git config --local core.hooksPath .githooks`. Do not change local config or publish saved settings, credentials, or private player data.

## Changelog and versioning

- Every commit, including docs, tests, tooling, and releases, must update `CHANGELOG.md`. Add a concise bullet under `[Unreleased]` and stage the changelog with the changes. Preserve published history. CI checks each commit, and the optional hook checks the staged changelog.
- Leave changes under `docs/**` out of `CHANGELOG.md` unless the user explicitly asks to include them. If a docs-only change is blocked by the changelog check, ask how to proceed rather than adding a placeholder entry.
- `VERSION` is the source of truth. Bump `MAJOR.MINOR.PATCH`: patch for fixes, minor for backward-compatible features, major for breaking changes; reset lower components. Pre-releases append `bN` (e.g. `0.1.0b1`); start at `b0` for each new production target and increase monotonically. Never reuse, overwrite, move, or delete published versions, tags, or assets.
- Leave `VERSION`, `StackChat/StackChat.toc`, and the version header in `README.md` unchanged in PRs. Only the repository owner cuts releases after contributions are merged.
- The release helper is `node scripts/release.mjs <prod|dev> [patch|minor|major]`, defaulting to patch. From production, bump the requested component and append `b0` for `dev` only. From a pre-release, `dev` increments `N` and `prod` removes the suffix; a valid bump argument is then ignored.
- The helper requires a clean `main` tree and index, reachable `origin`, matching metadata, release-note bullets, and an unused version/tag. It syncs version metadata, moves `[Unreleased]` notes into a dated version section, then creates commit `[release] VERSION` and annotated tag `vVERSION` locally. It never pushes. If Git fails after staging or committing, inspect the status, log, and tags before retrying; do not automatically reset work.

## Release authorization

- Do not commit, tag, push, or publish without explicit authorization. Only the upstream repository owner may authorize a release; verify identity from authenticated GitHub metadata (`gh api user --jq .login`) or ask for clarification. Do not infer ownership from local identity, Git author information, or a fork namespace.
- Confirm the release type, next version, and upstream remote before running the helper. Require a clean `main` tree and index, verify that the current upstream `main` is an ancestor of local `main`, and check that all unpublished commits belong in the release. Local `main` may be ahead; do not push source commits separately just to synchronize it.
- An explicit request from the verified owner to create and push a release authorizes both steps without a second confirmation. If only local release creation is authorized, ask before pushing. Publish with `git push --atomic origin main vVERSION`; never force-push a release tag.
- A newly created owner-pushed tag on `main` triggers packaging. GitHub uses the full changelog as the release notes and marks `bN` tags as pre-releases. Normal merges do not publish.
- Configure GitHub to require `pr-version`, `changelog`, and `validate` on PRs, restrict creation of `v*` tags to the owner, block updates/deletions, and enable immutable releases if available. Workflow checks do not replace repository rulesets.
