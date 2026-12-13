# package-tool

Todo-list for package-tool.

## Todo


## In Progress

## Done ✓

- [x] Reduce type complexity to avoid hitting solver limits:
  - [x] Remove defineConfig return type normalization (readwrite).
  - [x] Remove unnecessary SemVer type suggestion - at most just have the type error message suggest them, the current method doesn't provide autocomplete anyways.
- [x] Author string format type-checking.
  - [x] Certain managers expect author strings to be a specific format (e.g. pesde allows the form `name <email> (website)`, whereas ember expects a GitHub username).
  - [x] pkgtool should already be validating this when publishing.
