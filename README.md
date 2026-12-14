<p>
  <img src="L1001-visual-cropped.png" alt="L1001 visual" width="375">
</p>

**L1001 Translator** is a native translation workspace powered by the L1001 Python engine, with editable source and target columns, guidance for long works, and recoverable translation progress.

**[Download L1001 0.1](https://github.com/FL2744/L1001/releases/tag/v0.1)** — Apple Silicon · macOS 15+ · Developer ID signed and notarized.

Technical paper: [PDF](paper/L1001.pdf) · [LaTeX](paper/L1001.tex) · [Markdown](paper/L1001.md) · [Source bundle](paper/L1001-Source.zip)

![Native source and target workspace](paper/figures/native-workspace.png)

*Source and target editing with prepared English/French demonstration text.*

## Start translating

1. Download and unzip the release, move **L1001.app** to Applications, and open it. Python is bundled.
2. In **Connection**, choose **OpenAI** or **Virginia Tech ARC** and supply your own API key. The OpenAI default is **gpt-6-luna**; fetch available models or enter another compatible model ID.
3. Import **DOCX, HTML, Markdown, RTF, or TXT**, or type into the source column.
4. Set languages, style, and translation guidance, then choose **Translate / Resume**.
5. Refine the target and export **DOCX, HTML, Markdown, RTF, or TXT**. Save a `.l1001` project to keep both columns and settings.

## Guide a long work

The Python engine retains paragraph-aware token chunking, preceding source/target context, continuity notes, shared entity spellings, optional annotations and endnotes, retry handling, and atomic checkpoints. Seven translation styles and free-form instructions let you specify audience, terminology, tone, and formatting.

![Native guidance controls](paper/figures/native-guidance.png)

*Work metadata, translation guidance, chunk size, and annotation controls.*

## Keys and local files

Keys stay in memory unless you choose **Save to dotfile**. Saved keys use `~/.l1001-credentials.json`, a plaintext JSON file with owner-only permissions (`0600`), with separate OpenAI and VT ARC entries. The app does not use Keychain. Keys are excluded from projects, draft recovery, and checkpoints.

Documents and guidance are sent to the selected provider when translation starts. Draft recovery and checkpoints live in `~/Library/Application Support/L1001/`. Import, editing, and export work locally.

![Native connection controls](paper/figures/native-connection.png)

*Provider selection, optional dotfile storage, and model controls.*

## Editing and format limits

Both columns edit Markdown text. Basic document structure and emphasis are normalized on import; complex Word layouts, images, comments, tracked changes, and page geometry are not preserved. Check imported content and review model output and annotations before publication. Resuming translation can replace manual target edits; save a project copy first.

See the [native app guide](native/README.md) for build instructions, implementation details, and verification. The release includes an Apple Silicon binary. macOS 15 compatibility was checked through deployment targets and bundled-binary audits; a separate macOS 15 runtime test was not performed.

## Python command-line version

The original `L1001.py` remains available for terminal workflows. It accepts TXT, RTF, and DOCX and produces standalone HTML. Its defaults and checkpoint format are separate from the native app.

## First-time setup on macOS

Open Terminal and run these commands one at a time in your project directory:

```bash
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install --upgrade pip
python3 -m pip install -r requirements_long_work_translator_html.txt
```

The `.venv` folder is a private Python environment for this translator. It
prevents package-installation errors from macOS or Homebrew's protected system
Python.

## Choose a provider and enter its API key

At startup, the program offers two provider choices:

1. **OpenAI API** — uses the OpenAI Responses API and defaults to
   `gpt-5.4-nano`. Enter an OpenAI Platform API key when prompted.
2. **Virginia Tech ARC LLM API** — uses ARC's OpenAI-compatible Chat
   Completions endpoint at `https://llm-api.arc.vt.edu/api/v1`. Select an ARC
   model and enter your personal ARC API key when prompted.

To create an ARC key, sign in at <https://llm.arc.vt.edu/> and open
**User profile > Settings > Account > API keys**. ARC access is available to
Virginia Tech students, faculty, and staff. If you are off-campus and not on a Virginia Tech network, you will need to use the Cisco Secure Client VPN. Instructions here: 
<https://www.nis.vt.edu/ServicePortfolio/Network/RemoteAccess-VPN.html>

For either provider, key input is hidden. The script keeps the key only in
memory for the current run; it does not print it, write it into the script, or
save it in the checkpoint. Do not share either API key.

## Run the translator

With the virtual environment active, run:

```bash
python3 L1001.py
```

Follow the prompts to select the source file, languages, translation style,
chunk size, provider, and annotation options. A source file can be entered as a
filename when it is in this directory, for example:

```text
preface.txt
```

Otherwise, enter its full path.

Keep the Terminal window open during translation. The HTML output and checkpoint
data are written alongside the source file. If a run is interrupted, run the
same command again and accept the resume option when prompted.

## Normal use after the first setup

For each new Terminal session. In your project directory:

```bash
source .venv/bin/activate
python3 L1001.py
```

Choose a provider and enter its API key each time the script starts.

When finished, you can leave the virtual environment with:

```bash
deactivate
```

## Updating dependencies

If the script later reports a missing or outdated package, activate the virtual
environment and reinstall the requirements in your project directory:

```bash
source .venv/bin/activate
python3 -m pip install --upgrade -r requirements_long_work_translator_html.txt
```
