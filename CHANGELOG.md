<!-- markdownlint-disable-file MD024 -->

<!-- 
Guiding Principles:
* Changelogs are *for humans*, not machines.
* There should be an entry for every single version.
* The same types of changes should be grouped.
* Versions and sections should be linkable.
* The latest version comes first.
* The release date of each version is displayed.
* Mention whether you follow Semantic Versioning.

Types of changes:
* `Added` for new features.
* `Changed` for changes in existing functionality.
* `Deprecated` for soon-to-be removed features.
* `Removed` for now removed features.
* `Fixed` for any bug fixes.
* `Security` in case of vulnerabilities.
-->

# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/2.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.3] - 2026-12-14

### Fixed

- Fixed an incorrect wally CI login guide — wally reads `wally.toml` to figure out the registry to log into, but pkgtool writes it during publication. Use wally's `--api` option instead.

## [0.4.2] - 2026-12-14

### Changed

- `pkgtool init` and the docs now write `defineConfig`'s function as `function(config) ... end :: any`. Luau 0.742 and later (luau-lsp 1.71.0) reject the uncast function against `defineConfig`'s generic type; the manifest is still checked. Add `:: any` to existing manifests.

### Fixed

- Manifests type check on luau-lsp 1.71.0 (Luau 0.744 and later). Any manifest that left out an optional field, or a whole manager section, was rejected with an unreadable `DefinedManifest & Manifest<DefinedManifest>` error; a missing required field now reports only its own error.
- `defineConfig`'s pattern checks no longer report a false `...never` type error on luau-lsp 1.71.0 (Luau 0.750).

## [0.4.1] - 2026-12-14

### Changed

- Manifests are much cheaper to type check: a manifest using every manager section now takes about a fifth of the work it did, far under luau-lsp's complexity limit. `defineConfig` now returns the type of the table passed to it, instead of a read-write copy of the manifest type.
- An invalid `version` now lists suggested versions in its type error (`Did you mean: 1.2.0, 1.2.1, ...`). `version` no longer has a type that includes the suggestions; that type never gave autocomplete.

## [0.4.0] - 2026-12-14

### Added

- Every manager manifest field is now supported, checked when pkgtool runs (and in the editor, except the fields under *Changed*), and written to the generated manifest:
  - Ember: `homepage`, `visibility`, `dev_dependencies`, `peer_dependencies`, `features`, `feature_files`, `overrides`, `patches`, `mirrors`, `workspace`, `tools`, `scripts`, `studio`, `config` and `highlight`. Also a list of targets (written as `[[target]]`), the target fields `definitions` and `requires`, the `portable` environment, and path, Git and `{ workspace = true }` dependencies with `channel`, `key`, `optional`, `features` and `default_features`.
  - Wally: `place`, and the `dev` realm.
  - pesde: `workspace_members`, and path dependencies.
  - Forest: `mounts`, `overrides` and `excludes`.
- Keys that contain `-` in the manager's manifest are written with `_` in the `.pkg.luau` (e.g. `ember.dev_dependencies` is written as `dev-dependencies`).
- Warnings for dependencies that block publishing: pesde path dependencies, Ember path or Git dependencies without a `version`, and Ember channel dependencies.
- `rewriteRequires` rewrites requires of Ember `peer_dependencies`, and follows Ember's `config.<environment>_packages_out` folders.

### Changed

- Manifests are cheaper to type check, so large ones stay under luau-lsp's complexity limit. Dependency fields use a single record for editor inference and autocomplete while still being checked against each specifier form. Type errors for them now name the closest form's problems (`closest match: ...`).
- Rarely used, project-only fields are only checked when pkgtool runs, not in the editor: pesde's `overrides` and `patches`, and Ember's `features`, `feature_files`, `overrides`, `patches`, `mirrors`, `workspace`, `tools`, `scripts`, `studio`, `config` and `highlight`.

### Fixed

- `rewriteRequires` pointed Ember dependencies with a `roblox_server` target at `packages/roblox_server` instead of Ember's `packages/server`.

## [0.3.0] - 2026-12-13

### Added

- `pkgtool install [--with <manager>]` (alias `i`): writes one manager's manifest from the `.pkg.luau`, as `publish` does, and runs its install command, for developing and testing a package. The file is kept and regenerated on every install. `--locked` maps to each manager's locked install (`--locked`, or `--frozen` for Forest; Wally has none), and arguments after `--` are passed on. A file that pkgtool didn't generate, or that changed since it did, is only replaced with `--force`. pkgtool warns when the generated manifest or a new install folder isn't in `.gitignore`.
- `devManager` base field: the manager `pkgtool install` uses without `--with`.
- `rewriteRequires` warnings for Roblox targets (Wally, and pesde or Ember with a `roblox` or `roblox_server` environment), now that Roblox reads `.config` ModuleScripts for require-by-string aliases: a `.config.luau` or `.config.lua` in the source folder whose aliases point outside the package (other than at a dependency's link), and alias requires left unchanged that no config shipped in the package defines.

### Fixed

- `rewriteRequires` no longer parses `.config.luau` and `.config.lua` files in the source folder as source files.

## [0.2.0] - 2026-12-05

### Added

- `rewriteRequires` (base field, overridable per section): while publishing, requires of the package's dependencies (`require("@dep")`) become relative paths to where each manager installs them (Wally, pesde and Ember; not yet Forest), so a published package works without alias configuration on Lute and Roblox alike. Rewritten source files are staged and restored like generated manifests. Requires of paths inside a dependency (`@dep/sub`) fail publishing.
- Type error when `wally.include` is set without `wally.exclude`, since Wally still packages every file `include` doesn't match.

### Changed

- `--restore-backups` also restores source files left behind by an interrupted `rewriteRequires` run, such as `src/init.luau`, not just manifest files.

## [0.1.3] - 2026-12-02

### Added

- Check author format for managers (e.g. GitHub username for ember, `name <email> (website)` for pesde).
- Type-check fixtures in CI.

### Fixed

- Fix incorrect fixture file matching in tests.

### Changed

- Rename `tools` directory to `.lute`.

## [0.1.2] - 2026-12-02

### Fixed

- Fixed a bug with editor typechecking where fields that were mutually exclusive with a top-level field would be rejected even if the top-level field was not set.

## [0.1.1] - 2026-12-02

### Changed

- Clarified error message with `pkgtool version drop` on negative components. Previous versions are not tracked, so the tool cannot safely guess it.

## [0.1.0] - 2026-12-02

### Added

- `pkgtool publish`: publishes a `.pkg.luau` manifest to Wally, pesde, Ember and Forest, with dry runs, `--only`, `--skip`, `--continue`, and backups of existing manifest files that are restored afterwards.
- `pkgtool version bump | drop | set`: changes the version in the manifest, keeping comments and formatting.
- `pkgtool init`: creates `default.pkg.luau` and sets up type checking.
- `pkgtool setup`: installs the `defineConfig` type definitions to `~/.pkgtool/typedefs/<version>/` and points the project's `.luaurc` or `.config.luau` at them. `.config.luau` is edited in place, keeping comments and formatting, and `--config .config.luau` (also on `init`) creates one when the project has neither.
- `defineConfig` types that check manifests in the editor, and the same checks at runtime.
- Wally `include`, keeping `wally.toml` in the package when `exclude` or `.gitignore` would drop it, and pesde `overrides` and `patches`.
- Release builds for Windows, Linux and macOS that toolchain managers can install.

[unreleased]: https://github.com/AvuraSoft/package-tool/compare/v0.4.3...HEAD
[0.4.3]: https://github.com/AvuraSoft/package-tool/compare/v0.4.2...v0.4.3
[0.4.2]: https://github.com/AvuraSoft/package-tool/compare/v0.4.1...v0.4.2
[0.4.1]: https://github.com/AvuraSoft/package-tool/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/AvuraSoft/package-tool/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/AvuraSoft/package-tool/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/AvuraSoft/package-tool/compare/v0.1.3...v0.2.0
[0.1.3]: https://github.com/AvuraSoft/package-tool/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/AvuraSoft/package-tool/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/AvuraSoft/package-tool/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/AvuraSoft/package-tool/releases/tag/v0.1.0
