<h1 align="center">pkgtool</h1>

<p align="center">
  <strong>One typed manifest. Every Luau package manager.</strong>
</p>

<p align="center">
  <a href="https://github.com/AvuraSoft/package-tool/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/AvuraSoft/package-tool/ci.yml?branch=main&style=flat-square&label=CI" alt="CI status"></a>
  <a href="https://github.com/AvuraSoft/package-tool/releases/latest"><img src="https://img.shields.io/github/v/release/AvuraSoft/package-tool?include_prereleases&sort=semver&style=flat-square" alt="Latest release"></a>
  <a href="https://docs.avurasoft.com/package-tool/"><img src="https://img.shields.io/badge/docs-website-blue?style=flat-square" alt="Documentation"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/AvuraSoft/package-tool?style=flat-square" alt="MIT license"></a>
  <a href="https://github.com/luau-lang/lute"><img src="https://img.shields.io/badge/built%20with-Lute-00A2FF?style=flat-square" alt="Built with Lute"></a>
</p>

<p align="center">
  <a href="https://wally.run"><img src="https://img.shields.io/badge/Wally-supported-success?style=flat-square" alt="Wally"></a>
  <a href="https://pesde.dev"><img src="https://img.shields.io/badge/pesde-supported-success?style=flat-square" alt="pesde"></a>
  <a href="https://emberpm.dev"><img src="https://img.shields.io/badge/Ember-supported-success?style=flat-square" alt="Ember"></a>
  <a href="https://forest.dev"><img src="https://img.shields.io/badge/Forest-supported-success?style=flat-square" alt="Forest"></a>
</p>

<p align="center">
  <a href="https://docs.avurasoft.com/package-tool/getting-started/installation/">Installation</a>
  ·
  <a href="https://docs.avurasoft.com/package-tool/getting-started/quick-start/">Quick start</a>
  ·
  <a href="https://docs.avurasoft.com/package-tool/commands/">Commands</a>
  ·
  <a href="https://docs.avurasoft.com/package-tool/manifest/overview/">Manifest</a>
</p>

---

Describe your package once in a `.pkg.luau` file. `pkgtool publish` generates each manager's manifest, runs its publish command, then cleans up. **The `.pkg.luau` stays the only file you edit.**

```mermaid
flowchart LR
    M["default.pkg.luau"] --> W["wally.toml"] --> RW[("Wally")]
    M --> P["pesde.toml"] --> RP[("pesde")]
    M --> E["ember.toml"] --> RE[("Ember")]
    M --> F["forest.json"] --> RF[("Forest")]
```

## Features

- **Typed manifest**: checked by luau-lsp as you write, and again by pkgtool before anything runs.
- **One command, four registries**: publish to all of them at once, or pick some with `--only` / `--skip`.
- **Dry runs**: `--dry-run` runs each manager's own dry run before anything goes live.
- **Safe with existing files**: an existing `wally.toml` or similar is backed up and restored, even on failure or Ctrl+C.
- **Requires that resolve anywhere**: `rewriteRequires` turns `require("@dep")` into each manager's install path while publishing, so consumers need no alias setup.
- **Development installs**: `pkgtool install --with pesde` writes `pesde.toml` and installs your dependencies, with no second copy to maintain.
- **Version bumping**: `pkgtool version bump minor` updates the version and keeps comments and formatting intact.

## Install

Add `AvuraSoft/package-tool` to your toolchain manager under the tool name `pkgtool`. For example, with [Rokit](https://github.com/rojo-rbx/rokit):

```sh
rokit add AvuraSoft/package-tool pkgtool
```

pkgtool *runs* the package managers rather than replacing them, so **install the ones you publish to as well**. See [Installation](https://docs.avurasoft.com/package-tool/getting-started/installation/) for details.

## Usage

```sh
pkgtool init               # writes default.pkg.luau and sets up type checking
pkgtool install            # installs dependencies with one manager, for development
pkgtool publish --dry-run  # each manager's own dry run
pkgtool publish
```

```luau
const defineConfig: typeof(require("@pkgtool/config")) = function(config)
	return config
end :: any

return defineConfig({
	name = "my-scope/my-package",
	version = "1.0.0",
	license = "MIT",

	wally = { realm = "shared" },
	pesde = { target = { environment = "luau", lib = "src/init.luau" } },
	ember = { target = { environment = "luau", main = "src/init.luau" } },
	forest = { platform = "roblox", root = "src/init.luau", visibility = "public" },
})
```

Each section takes that manager's own manifest fields. See [the manifest docs](https://docs.avurasoft.com/package-tool/manifest/overview/) for the full reference and [Authentication](https://docs.avurasoft.com/package-tool/guides/authentication/) for publishing from CI.

## Contributing

See [Development](https://docs.avurasoft.com/package-tool/contributing/development/) and [Releasing](https://docs.avurasoft.com/package-tool/contributing/releasing/).

## Disclaimer

pkgtool is an independent, community project. It is not affiliated with, endorsed by, sponsored by, or otherwise officially connected to Roblox Corporation, the Luau project, the Lute project, or any package manager it supports (including Wally, pesde, Ember and Forest) or their maintainers. All product names, logos and trademarks are the property of their respective owners and are used here only to describe compatibility.

## License

[MIT](LICENSE). [src/lib/cli.luau](src/lib/cli.luau) and [src/lib/toml.luau](src/lib/toml.luau) are modified from [Lute](https://github.com/luau-lang/lute) batteries, under the MIT license in [licenses/LICENSE-lute](licenses/LICENSE-lute).

<p align="center">
  <a href="https://devforum.roblox.com/t/introducing-the-scds-rating-system-a-new-way-to-disclose-ai-usage/4739654"><img src="docs/public/oie.png" alt="SCDS-2 AI usage disclosure badge: OIB" width="96" align="middle"></a>
  &nbsp;
  Occasional AI usage for implementation, impacting experience.
</p>
