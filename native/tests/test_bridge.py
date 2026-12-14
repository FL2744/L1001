import contextlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
import bridge as b

class BridgeTests(unittest.TestCase):
 def setUp(self):
  self.temp = tempfile.TemporaryDirectory()
  self.root = Path(self.temp.name)
 def tearDown(self): self.temp.cleanup()
 def test_all_formats_roundtrip_unicode(self):
  source = '# Bonjour\n\nA **bold** phrase. مرحبا بالعالم — café.\n\n- First\n- Second\n'
  for suffix in ['md', 'html', 'txt', 'docx', 'rtf']:
   with self.subTest(format=suffix):
    path = self.root / ('result.' + suffix)
    b.export_document(path, source, 'Test', 'Arabic')
    result = b.import_document(path)
    self.assertIn('Bonjour', result)
    self.assertIn('مرحبا بالعالم', result)
    self.assertIn('café', result)
    self.assertIn('Second', result)
 def test_html_removes_active_content(self):
  result = b.to_markdown('<h1>Safe</h1><script>danger()</script><p onclick="oops()">Text</p><img src="https://example.com/tracker">')
  self.assertIn('# Safe', result)
  self.assertNotIn('danger', result)
  self.assertNotIn('tracker', result)
 def test_docx_tables_in_order(self):
  doc = b.Document(); doc.add_paragraph('Before'); table = doc.add_table(rows=2, cols=2)
  table.cell(0,0).text = 'Name'; table.cell(0,1).text = 'Value'; table.cell(1,0).text = 'Alice'; table.cell(1,1).text = '42'
  doc.add_paragraph('After'); path = self.root / 'table.docx'; doc.save(path)
  text = b.import_document(path)
  self.assertLess(text.index('Before'), text.index('Alice')); self.assertLess(text.index('Alice'), text.index('After'))
 def test_endnotes_remain_linked_after_editable_conversion(self):
  html = '<p><strong>Paris</strong><sup class="endnote-reference"><a href="#endnote-1">1</a></sup></p><section class="endnotes"><ol><li id="endnote-1"><p><strong>Paris</strong> A city. <a class="endnote-backlink" href="#endnote-ref-1">↩</a></p></li></ol></section>'
  text = b.to_markdown(html)
  self.assertIn('[^1]', text)
  self.assertIn('[^1]: **Paris** A city.', text)
  rendered = b.render_html(text)
  self.assertIn('id="fn:1"', rendered)
  self.assertIn('href="#fn:1"', rendered)
 def options(self):
  return dict(provider='OpenAI', model='test-model', chunkTokens=256, style='2', targetLanguage='French', guidance='Keep technical terms', annotations=False)
 def test_checkpoint_resume_guidance_and_no_credentials(self):
  options = self.options()
  b.configure(options, 'private-test-key')
  request = dict(options=options, source=('A paragraph with many words. ' * 80 + '\n\n') * 3, workspace=str(self.root), key='private-test-key')
  calls = []
  def fake(client, prompt, number, count):
   calls.append(prompt)
   if number == 2: raise RuntimeError('Interrupted')
   return dict(translated_html='<p>Bonjour.</p>', entities=[], continuity_notes='Keep Bonjour consistent')
  with patch.object(b.core, 'translate_chunk', fake), contextlib.redirect_stdout(io.StringIO()):
   with self.assertRaises(RuntimeError): b.translate(request, client=object())
  checkpoint = next(self.root.glob('*/checkpoint.json'))
  state = json.loads(checkpoint.read_text()); self.assertEqual(state['next'], 1)
  self.assertNotIn('private-test-key', checkpoint.read_text())
  self.assertIn('Keep technical terms', calls[0])
  count = 0
  def success(client, prompt, number, total):
   nonlocal count
   count += 1
   self.assertGreater(number, 1)
   self.assertIn('Keep Bonjour consistent', prompt)
   return dict(translated_html='<p>Bonjour.</p>', entities=[], continuity_notes='Keep Bonjour consistent')
  with patch.object(b.core, 'translate_chunk', success), contextlib.redirect_stdout(io.StringIO()): b.translate(request, client=object())
  self.assertGreater(count, 0)
  with patch.object(b.core, 'translate_chunk', side_effect=AssertionError('Should reuse checkpoint')), contextlib.redirect_stdout(io.StringIO()): b.translate(request, client=object())
 def test_provider_routing(self):
  payload = json.dumps(dict(translated_html='<p>Bonjour.</p>', entities=[], continuity_notes=''))
  class Responses:
   def create(self, **kwargs):
    self.kwargs = kwargs
    return SimpleNamespace(status='completed', output_text=payload)
  class Completions:
   def create(self, **kwargs):
    self.kwargs = kwargs
    return SimpleNamespace(choices=[SimpleNamespace(message=SimpleNamespace(content=payload), finish_reason='stop')])
  responses = Responses(); completions = Completions()
  client = SimpleNamespace(responses=responses, chat=SimpleNamespace(completions=completions))
  for provider in ['OpenAI', 'VT ARC']:
   options = self.options(); options['provider'] = provider; b.configure(options, 'test-only')
   b.core.translate_chunk(client, 'Source', 1, 1)
  self.assertFalse(responses.kwargs['store'])
  self.assertIn('messages', completions.kwargs)
  self.assertEqual(b.core.API_BASE_URL, b.ARC_URL)

if __name__ == '__main__': unittest.main()
