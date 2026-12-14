"""JSON-lines adapter for the upstream L1001 Python engine. No web runtime."""
import contextlib
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from html import escape

if getattr(sys, 'frozen', False):
    os.environ['TIKTOKEN_CACHE_DIR'] = str(Path(sys._MEIPASS) / 'token_cache')

import l1001_core as core
from bs4 import BeautifulSoup
from markdownify import markdownify
import markdown
from docx import Document

ARC_URL = 'https://llm-api.arc.vt.edu/api/v1'

def emit(kind, **values):
    print(json.dumps(dict(type=kind, **values), ensure_ascii=False), flush=True)

def clean_html(value):
    soup = BeautifulSoup(value, 'html.parser')
    for tag in soup(['script', 'style', 'iframe', 'object', 'embed', 'link', 'meta']):
        tag.decompose()
    for tag in soup.find_all(True):
        for attr in list(tag.attrs):
            if attr.lower().startswith('on') or attr in ('src', 'srcset', 'style', 'background'):
                del tag[attr]
        if tag.get('href', '').strip().lower().startswith(('javascript:', 'data:')):
            del tag['href']
    return str(soup.body or soup)

def to_markdown(value):
    soup = BeautifulSoup(clean_html(value), 'html.parser')
    notes = []
    for note in soup.select('.endnotes li[id]'):
        number = note.get('id', '').removeprefix('endnote-')
        for backlink in note.select('.endnote-backlink'):
            backlink.decompose()
        notes.append(f"[^{number}]: " + markdownify(str(note), strip=['li'], heading_style='ATX').strip())
    for reference in soup.select('.endnote-reference'):
        link = reference.find('a')
        if link:
            number = link.get('href', '').removeprefix('#endnote-')
            reference.replace_with(f'[^{number}]')
    for section in soup.select('.endnotes'):
        section.decompose()
    text = markdownify(str(soup), heading_style='ATX', bullets='-').strip()
    return text + ('\n\n' + '\n\n'.join(notes) if notes else '')

def import_document(path):
    path = Path(path)
    suffix = path.suffix.lower()
    if suffix in ('.txt', '.md', '.markdown'):
        return core.read_text_file(path)
    if suffix == '.docx':
        document = Document(path)
        blocks = []
        from docx.table import Table
        for block in document.iter_inner_content():
            if isinstance(block, Table):
                rows = [[cell.text.replace('|', '\\|').replace('\n', '<br>') for cell in row.cells] for row in block.rows]
                if rows:
                    blocks.append('\n'.join(['| ' + ' | '.join(rows[0]) + ' |', '| ' + ' | '.join(['---'] * len(rows[0])) + ' |'] + ['| ' + ' | '.join(row) + ' |' for row in rows[1:]]))
            else:
                rendered = ''.join(('**' + run.text + '**') if run.bold else ('*' + run.text + '*') if run.italic else run.text for run in block.runs) or block.text
                style = (block.style.name or '').lower()
                if style.startswith('heading ') and style[-1:].isdigit():
                    rendered = '#' * min(6, int(style[-1])) + ' ' + rendered
                elif 'list bullet' in style:
                    rendered = '- ' + rendered
                elif 'list number' in style:
                    rendered = '1. ' + rendered
                blocks.append(rendered)
        return '\n\n'.join(blocks).strip()
    if suffix in ('.html', '.htm'):
        return to_markdown(core.read_text_file(path))
    if suffix == '.rtf':
        converted = subprocess.run(['/usr/bin/textutil', '-convert', 'html', '-stdout', str(path)], check=True, capture_output=True)
        return to_markdown(converted.stdout.decode('utf-8'))
    raise ValueError('Choose a DOCX, HTML, Markdown, RTF, or TXT document.')

def render_html(text, title='', language=''):
    body = clean_html(markdown.markdown(text, extensions=['tables', 'fenced_code', 'footnotes', 'sane_lists']))
    lang = core.infer_html_lang(language)
    direction = core.html_direction(lang)
    return f'<!doctype html><html lang="{escape(lang)}" dir="{direction}"><head><meta charset="utf-8"><title>{escape(title)}</title></head><body>{body}</body></html>'

def export_document(path, text, title='', language=''):
    path = Path(path)
    suffix = path.suffix.lower()
    html = render_html(text, title, language)
    if suffix in ('.md', '.markdown'):
        core.atomic_write_text(path, text)
    elif suffix in ('.html', '.htm'):
        core.atomic_write_text(path, html)
    elif suffix == '.txt':
        soup = BeautifulSoup(html, 'html.parser')
        core.atomic_write_text(path, soup.body.get_text('\n').strip() + '\n')
    elif suffix in ('.rtf', '.docx'):
        # macOS's native document converter preserves basic rich text, tables and links.
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'source.html'
            result = Path(directory) / ('result' + suffix)
            source.write_text(html, encoding='utf-8')
            subprocess.run(['/usr/bin/textutil', '-convert', suffix[1:], '-output', str(result), str(source)], check=True, capture_output=True)
            data = result.read_bytes()
            temp = path.with_name(path.name + '.tmp')
            temp.write_bytes(data)
            os.replace(temp, path)
    else:
        raise ValueError('Choose DOCX, HTML, MD, RTF, or TXT for export.')

def configure(options, key):
    if not key.strip():
        raise ValueError('Enter your API key in Connection.')
    if options.get('provider') not in ('OpenAI', 'VT ARC'):
        raise ValueError('Unknown provider.')
    core.API_BASE_URL = ARC_URL if options['provider'] == 'VT ARC' else ''
    core.MODEL = options['model'].strip()
    if not core.MODEL:
        raise ValueError('Enter a model ID or fetch the available models.')
    core.MAX_SOURCE_TOKENS_PER_CHUNK = int(options.get('chunkTokens', 3500))
    if not 256 <= core.MAX_SOURCE_TOKENS_PER_CHUNK <= 16000:
        raise ValueError('Chunk size must be between 256 and 16000 tokens.')
    core.ANNOTATIONS_ENABLED = options.get('annotations', False)
    core.ANNOTATION_SCOPE = options.get('annotationScope', core.ANNOTATION_SCOPE)
    core.ANNOTATION_NOTE_GUIDANCE = options.get('annotationGuidance', core.ANNOTATION_NOTE_GUIDANCE)
    core.TRANSLATION_STYLE, core.TRANSLATION_STYLE_INSTRUCTION = core.TRANSLATION_STYLE_OPTIONS[str(options.get('style', '2'))]
    core.REASONING_EFFORT = options.get('reasoning', 'medium')
    # Explicit credentials only: do not consult a home-directory .env file.
    return core.OpenAI(api_key=key, base_url=core.API_BASE_URL or None, timeout=core.API_TIMEOUT_SECONDS, max_retries=0)

def translate(request, client=None):
    options = request['options']
    client = client or configure(options, request.get('key', ''))
    text = request['source']
    if not text.strip():
        raise ValueError('The source document is empty.')
    metadata = core.WorkMetadata(title=options.get('title', ''), author=options.get('author', ''),
        source_language=options.get('sourceLanguage', 'Auto-detect'), source_details=options.get('sourceDetails', ''),
        target_language=options.get('targetLanguage', ''), target_details=options.get('guidance', ''))
    if not metadata.target_language.strip():
        raise ValueError('Enter a target language.')
    encoding = core.get_encoding()
    chunks = core.build_chunks(text, core.MAX_SOURCE_TOKENS_PER_CHUNK, encoding)
    fingerprint = hashlib.sha256(json.dumps({'source': text, 'options': options, 'version': 1}, sort_keys=True).encode()).hexdigest()
    workspace = Path(request['workspace']) / fingerprint
    workspace.mkdir(parents=True, exist_ok=True)
    state_path = workspace / 'checkpoint.json'
    state = json.loads(state_path.read_text()) if state_path.exists() else {'next': 0, 'entities': [], 'continuity': '', 'fragments': [], 'warnings': []}
    registry = core.EntityRegistry(state['entities'])
    emit('progress', completed=state['next'], total=len(chunks), message='Resuming checkpoint' if state['next'] else 'Preparing translation')
    for index in range(state['next'], len(chunks)):
        emit('progress', completed=index, total=len(chunks), message=f'Translating chunk {index + 1} of {len(chunks)}')
        prompt = core.build_chunk_prompt(chunk=chunks[index], chunk_count=len(chunks), metadata=metadata, registry=registry,
            previous_source_tail=core.tail_by_tokens(chunks[index-1].text if index else '', core.CONTEXT_TAIL_TOKENS, encoding),
            previous_target_tail=core.tail_by_tokens(state['fragments'][-1] if state['fragments'] else '', core.CONTEXT_TAIL_TOKENS, encoding),
            previous_continuity_notes=state['continuity'])
        # Upstream retry logging must not corrupt the JSON-lines protocol or expose credentials.
        with contextlib.redirect_stdout(sys.stderr):
            payload = core.translate_chunk(client, prompt, index + 1, len(chunks))
        if core.ANNOTATIONS_ENABLED:
            fragment, warnings = core.process_entity_markers(payload['translated_html'], payload['entities'], registry)
        else:
            fragment, warnings = core.ENTITY_MARKER_RE.sub(r'\2', payload['translated_html']), []
        fragment = clean_html(fragment)
        if not BeautifulSoup(fragment, 'html.parser').get_text().strip():
            raise ValueError('The model returned no translated text.')
        state['fragments'].append(fragment)
        state.update(next=index+1, entities=registry.entries, continuity=payload['continuity_notes'])
        state['warnings'].extend(warnings)
        core.atomic_write_json(state_path, state)
        emit('partial', text=to_markdown('\n'.join(state['fragments'])), completed=index+1, total=len(chunks))
    chunks_dir = workspace / 'chunks'
    chunks_dir.mkdir(exist_ok=True)
    for index, fragment in enumerate(state['fragments']):
        core.atomic_write_text(core.chunk_file_path(chunks_dir, index), fragment)
    html = core.build_document(chunks_dir=chunks_dir, chunk_count=len(chunks), metadata=metadata, registry=registry)
    # Keep the original annotated HTML as an archival result; editors use portable Markdown.
    core.atomic_write_text(workspace / 'original.html', html)
    soup = BeautifulSoup(html, 'html.parser')
    for tag in soup.select('header, footer'):
        tag.decompose()
    result = to_markdown(str(soup.body or soup))
    emit('result', text=result, completed=len(chunks), total=len(chunks), warnings=state['warnings'], entities=len(registry.entries))

def main():
    request = json.loads(sys.stdin.readline())
    key = request.get('key', '')
    try:
        action = request['action']
        if action == 'import':
            emit('result', text=import_document(request['path']))
        elif action == 'export':
            export_document(request['path'], request['text'], request.get('title', ''), request.get('language', ''))
            emit('result', message='Export complete')
        elif action == 'models':
            client = core.OpenAI(api_key=key, base_url=ARC_URL if request['provider'] == 'VT ARC' else None, timeout=30)
            emit('models', models=sorted(m.id for m in client.models.list()))
        elif action == 'translate':
            translate(request)
        else:
            raise ValueError('Unknown action.')
    except Exception as error:
        message = str(error)
        if key:
            message = message.replace(key, '[redacted]')
        emit('error', message=message)
        return 1
    return 0

if __name__ == '__main__':
    raise SystemExit(main())
