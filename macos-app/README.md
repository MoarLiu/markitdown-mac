# MarkItDown Mac

Native macOS shell for Microsoft MarkItDown.

The app does not require end users to run `pip install markitdown`. The build script creates a bundled PyInstaller runner from the local `packages/markitdown` source and copies it into `dist/MarkItDown Mac.app`.

## Build and Run

```bash
./script/build_and_run.sh
```

Useful modes:

```bash
./script/build_and_run.sh --build-only
./script/build_and_run.sh --verify
./script/build_and_run.sh --rebuild-runner
```

The first build creates `build/markitdown-python` and installs build-time Python dependencies there. Those files are not needed on a user's Mac once the `.app` bundle has been built.

## Package

```bash
./script/package-dmg.sh
```

The packaging script builds a release app bundle, signs it ad-hoc, creates a DMG under `release/`, and writes a matching SHA-256 checksum file.
