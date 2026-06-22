# MarkItDown Mac 0.1.0

First macOS app release for converting local documents to Markdown without requiring users to install MarkItDown with pip.

## Highlights

- Native macOS SwiftUI app for dragging files/folders into a conversion queue.
- Bundled PyInstaller-based MarkItDown runner, so the user does not need to install Python packages manually.
- Recursive directory import and source-adjacent Markdown output by default.
- Finder/open actions for converted Markdown output.
- CID placeholder detection for PDFs whose text layer converted poorly.
- LLM Vision OCR configuration and retry flow for OCR-needed files.

## Artifact

- `MarkItDown-Mac-0.1.0-macos-arm64.dmg`
- SHA-256: `c24b42007734104b99da26adb33deb6232c69a0dab3037e58415974b1a456af9`

## Notes

- macOS 13.0 or later.
- arm64 build.
- Ad-hoc signed, not notarized. macOS Gatekeeper may warn on first launch.
- Actual LLM Vision OCR requires the user to configure an OpenAI-compatible API key in the app.
