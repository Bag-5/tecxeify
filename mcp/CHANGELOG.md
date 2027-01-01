# Changelog

All notable changes to `tecxeify-mcp` are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed
- Symlink/junction-aware destination guard (`realpath` on nearest existing
  ancestor); symlinks are no longer followed during template copy or
  validation walks.
- Tool failures now return proper MCP error results (`isError: true`)
  instead of ordinary text.

### Added
- Packaged-install CI test: packs the npm tarball, installs it into a clean
  directory, and runs the smoke test from the installed copy.
- Unit tests (`node --test test/`) covering name/port validation, overwrite
  behaviour, repo-boundary refusal, junction bypass, missing paths, and
  placeholder detection.
- Tag-triggered release workflow (`.github/workflows/release-mcp.yml`).

## [0.1.0] - 2026-12-31

### Added
- Initial release: `scaffold_app`, `validate_scaffold`, `check_ports`,
  `get_doc` tools plus `tecxeify://docs/...` resources.
- `npx -y tecxeify-mcp` distribution (stdio transport).
