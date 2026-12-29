// What the two research pages promise, held against the code and the house rules. No browser needed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const file = (name) => readFileSync(new URL(`../docs/${name}`, import.meta.url), 'utf8');
/** A page as a reader sees it: no scripts, no tags, one space between words. */
const words = (html) => html.replace(/<(script|style)[\s\S]*?<\/\1>/g, ' ').replace(/<[^>]+>/g, ' ').replace(/&amp;/g, '&').replace(/&[a-z]+;/g, ' ').replace(/\s+/g, ' ');
const interview = file('interview-transcription.html'), names = file('hide-names.html');

test('the paragraph for an ethics form says what the transcriber really downloads, and from where', () => {
  const said = words(/<blockquote id="ethics">([\s\S]*?)<\/blockquote>/.exec(interview)[1]);
  const worker = file('transcribe-worker.js'), reader = file('transcribe.js'), tool = file('tool.js');
  // the engine, and the part of it that does the sums, both come from jsDelivr
  assert.match(worker, /const ENGINE = 'https:\/\/cdn\.jsdelivr\.net\/npm\/@huggingface\/transformers@/);
  assert.match(worker, /https:\/\/cdn\.jsdelivr\.net\/npm\/onnxruntime-web@/);
  assert.match(said, /Transformers\.js and ONNX Runtime Web\) from the jsDelivr network/);
  // the model comes from Hugging Face, which is where the engine looks unless told otherwise, and it is one of these two
  assert.doesNotMatch(worker, /remoteHost|remotePathTemplate|localModelPath/);
  assert.deepEqual([...reader.matchAll(/id: '([^']+)'/g)].map((m) => m[1]), ['onnx-community/whisper-tiny', 'onnx-community/whisper-base']);
  assert.match(said, /a Whisper speech model \(base or tiny size\) from Hugging Face/);
  // the worker is allowed to reach those two and nowhere else
  const allowed = /\/transcribe-worker\.js[\s\S]*?connect-src ([^\n;]+)/.exec(file('_headers'))[1].trim().split(' ');
  assert.ok(allowed.length && allowed.every((host) => /^https:\/\/(cdn\.jsdelivr\.net|huggingface\.co|\*\.hf\.co|\*\.huggingface\.co)$/.test(host)), allowed.join(' '));
  // nothing in the transcriber stores or sends: the one request it makes is for the sample recording
  for (const code of [worker, reader, tool, file('transcript.js')]) assert.doesNotMatch(code, /XMLHttpRequest|sendBeacon|WebSocket|EventSource|localStorage|sessionStorage|indexedDB|document\.cookie|method:/);
  assert.deepEqual([...`${worker}${reader}${tool}`.matchAll(/fetch\(([^)]*)\)/g)].map((m) => m[1]), ["'assets/sample.m4a'"]);
  assert.match(said, /not uploaded/);
  assert.match(said, /does not store the recording or the transcript/);
  // and the hand-off to Hide Names only ever answers a page of this site
  assert.match(tool, /e\.origin === location\.origin[^\n]*postMessage\(\{ transcript: area\.value, name \}, location\.origin\)/);
  assert.equal(tool.match(/postMessage/g).length, 1);
});

test('neither page promises more than it does', () => {
  for (const page of [interview, names]) {
    const text = words(page), head = page.slice(0, page.indexOf('</head>'));
    assert.doesNotMatch(`${text} ${head}`, /HIPAA|GDPR|complian|certif|guarantee|de-identif|anonymi[sz]ed|\$\s?\d|Echo Pro|"price"/i);
    // "approve" only ever comes with a no
    for (const sentence of text.split(/(?<=[.?])\s/).filter((s) => /approv/i.test(s))) assert.match(sentence, /\b(No|not|no)\b|\?$/, sentence);
    assert.doesNotMatch(`${text} ${head}`, /[\u2014\u2013]|\p{Extended_Pictographic}/u);
  }
  const text = words(names);
  for (const care of ['Echo can miss names.', 'Read the whole result yourself before anyone else sees it.', 'does not by itself make someone impossible to identify', 'A job title can still give them away.', 'Keep the key apart from the transcript.']) assert.ok(text.includes(care), care);
  assert.match(text, /Does this make my transcript anonymous\? Not by itself\./);
  // the store app does not have this yet, and the page must not hint that it does
  assert.match(text, /Hide Names is on this web page only\./);
  assert.doesNotMatch(words(interview), /app[^.]*Hide Names|Hide Names[^.]*\bapp\b/i);
});

test('both pages are in the sitemap, on the front page and under every other guide', () => {
  const guides = ['transcribe-audio', 'voice-memo-to-text', 'audio-to-srt', 'meeting-transcript-without-a-bot', 'interview-transcription', 'hide-names'];
  for (const slug of guides) {
    assert.ok(file('sitemap.xml').includes(`<loc>https://echo.jaybulb.com/${slug}</loc>`), slug);
    assert.ok(file('index.html').includes(`<a href="/${slug}">`), `front page: ${slug}`);
    for (const other of guides.filter((g) => g !== slug)) assert.ok(file(`${slug}.html`).includes(`<a href="/${other}">`), `${slug} to ${other}`);
  }
});

test('the footer is the same on every guide', () => {
  const foot = (html) => html.slice(html.indexOf('<footer class="foot">'));
  for (const page of [interview, names]) assert.equal(foot(page), foot(file('transcribe-audio.html')));
});
