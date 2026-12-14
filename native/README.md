# L1001 for macOS

A native SwiftUI/AppKit translation workspace backed by the **Python L1001 engine** from this repository. No browser implementation or web app is used. The interface follows ARC-Explorer's monochrome typography, numbered workspace sections, sidebar, bordered panels, and light/dark appearance.

## Launch

Open `dist/L1001.app`. This build targets Apple Silicon and macOS 15 or later. The app bundles its Python runtime, packages, and tokenizer data; users do not need to install Python. The published 0.1 release is Developer ID signed, notarized, and stapled. Local developer builds are ad-hoc signed.

1. In **Connection**, choose OpenAI or Virginia Tech ARC and enter your own personal API key. Use **Save to dotfile** or **Load saved key** to store or retrieve it in `~/.l1001-credentials.json`.
2. OpenAI defaults to `gpt-6-luna`. Fetch available models, then choose a model compatible with the provider. A model ID can also be entered directly.
3. Import a DOCX, HTML, MD, RTF, or TXT source, or paste/type directly in the source column.
4. In **Guidance**, select source/target languages, translation style, work metadata, and free-form guidance. Configure chunk size and optional annotations.
5. Choose **Translate / Resume**. The target updates after each completed chunk. Stop retains completed checkpoints.
6. Edit both columns when the engine is idle, save a `.l1001` project, and export the current target as DOCX, HTML, MD, RTF, or TXT.

## Preserved Python capabilities

- Paragraph-aware token chunking and natural boundaries for long works.
- Previous source/target tails, continuity notes, and a shared entity spelling glossary.
- Seven styles: literal, faithful and balanced, domesticated, readable, accessible, literary, academic.
- Title, author, source context, target language, and additional translation guidance.
- Optional first-occurrence entity annotations, custom annotation scope and note guidance, deduplication, and endnotes.
- OpenAI Responses API with structured output and reasoning controls; ARC Chat Completions.
- Retry/backoff behavior, output validation, atomic checkpoints, and resume.
- Right-to-left HTML export based on target language.

The adapter directly calls the upstream Python chunking, prompt, translation, entity, and HTML assembly functions. `engine/l1001_core.py` is copied from repository revision `9080e2cec7ec479a63f1c2fba8e8c8fdd31008fb`. Its changes are the default OpenAI model (`gpt-6-luna`) and detection of ARC output-limit truncation. `engine/bridge.py` adds document conversion, a JSON-lines protocol, and noninteractive checkpoint orchestration.

## Editing and conversion

The source and target are **Markdown text editors**, with native selection, undo, find, spell-check commands, Unicode support, and independent scrolling. They are not WYSIWYG page-layout editors. DOCX and RTF are normalized on import; basic headings, paragraphs, lists, emphasis, and tables are supported. Complex Word layouts, images, tracked changes, comments, headers, and page geometry are not preserved. RTF conversion uses the macOS document converter. HTML imports remove scripts and external resources. Footnotes remain editable Markdown footnotes and are rendered for rich-text export.

Exports always use the current target, including manual edits. TXT removes formatting. HTML renders Markdown, and DOCX/RTF are produced through macOS `textutil`. The original annotated HTML is retained alongside each local checkpoint.

## Credentials and recovery

API keys travel to the engine over an anonymous stdin pipe, never command-line arguments. They are held in memory unless explicitly saved to `~/.l1001-credentials.json` and are excluded from `.l1001` files, checkpoints, and recovery. This JSON dotfile stores separate `OpenAI` and `VT ARC` entries as plain-text strings, with owner-only permissions (`0600`). Saving is atomic. Symbolic links, extra hard links, files owned by another user, and malformed JSON are rejected. Provider changes clear the in-memory key; **Load saved key** loads the chosen provider. **Forget saved key** removes only that provider’s entry. The app does not access Keychain or migrate any previously saved Keychain entries.

Documents and guidance are sent only when the user starts translation. Model discovery calls the selected provider's model-list endpoint. OpenAI requests retain upstream `store=False`.

Draft recovery and checkpoint data are stored locally in `~/Library/Application Support/L1001/`. Projects contain the source, edited target, settings, and a workspace identifier; checkpoint files remain local to this Mac. A checkpoint is reused only when the full source and translation settings match. Changing either creates a separate checkpoint. Restarting translation can replace manual target edits, so the app asks first. Save a project copy before doing so. Use **Show local checkpoints** to inspect or remove local working data.

## Build from source

Install a macOS-15-compatible Python (the release uses portable CPython 3.13.18) and Xcode Command Line Tools. From this directory:

```sh
python3.13 -m venv .venv
.venv/bin/pip install -r engine/requirements-lock.txt
.venv/bin/python -m unittest discover -s tests -v
./scripts/build.sh
open dist/L1001.app
```

`swift run` also works after installing Python dependencies in `.venv`. The release build bundles the interpreter with PyInstaller, compiles Swift in release mode, and ad-hoc signs the resulting app. Build separately on Intel if an Intel package is required.

## Verification

Automated tests cover multilingual round trips through all five formats, DOCX table order, HTML cleanup, linked endnotes, interrupted-run recovery, credential exclusion from checkpoints, guidance propagation, and both provider request paths using mocked clients. Live provider translations require a user's key and are not part of the offline test suite.

## Release signing

For a distributable build, use a Python interpreter and dependencies whose deployment targets support macOS 15. Set `PYTHON_BIN` to its virtual-environment interpreter when running `scripts/build.sh`. `scripts/sign-release.py` audits every bundled Mach-O binary before Developer ID signing. `scripts/release.sh` submits for notarization, staples the ticket, verifies Gatekeeper acceptance, and writes the distribution ZIP and checksums. Signing identity and notary profile are supplied through environment variables; see the script. The public 0.1 package is Apple Silicon only.

The icon is compiled from `Assets/L1001.icon` using Xcode’s asset compiler, with a native icon catalog for macOS 26+ and a generated ICNS fallback for macOS 15. Build 3 of version 0.1 corrects the inset gray icon frame.
