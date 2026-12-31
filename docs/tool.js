// The transcriber on the guide pages: fills <div class="tool" data-show="txt|srt">. The work is in transcribe.js.
import { transcribe, stop } from './transcribe.js';
import { txt, srt, vtt } from './transcript.js';

const LANGUAGES = 'en es fr de it pt nl pl uk ru cs ro hu el sv da no fi tr ar he fa hi ur bn ta id ms tl vi th zh ja ko'.split(' ');
const FORMATS = { txt: ['Text', txt], srt: ['SRT', srt], vtt: ['VTT', vtt] };
const PROBLEMS = {
  unreadable: 'This browser can’t open that file. Try an MP3, M4A or WAV, or try another browser.',
  silent: 'That file has no sound in it.',
  engine: 'The speech model didn’t load. Check your connection and try again.',
};
const clock = (s) => (s < 60 ? `${Math.round(s)} seconds` : `${Math.floor(s / 60)} min ${Math.round(s % 60)} s`);
const names = new Intl.DisplayNames(['en'], { type: 'language' });

const tool = document.querySelector('.tool');
let show = tool.dataset.show || 'txt', texts = {}, name = 'transcript', running = false;

tool.innerHTML = `
  <div class="tool-drop">
    <p class="tool-title">Drop a recording here</p>
    <p class="tool-note">Audio or video. It stays on this device.</p>
    <div class="cta">
      <label class="btn btn-solid">Choose a file<input type="file" accept="audio/*,video/*"></label>
      <button class="btn btn-ghost" type="button" data-do="sample">Try a sample</button>
    </div>
  </div>
  <div class="tool-set">
    <label>Language <select name="language"><option value="auto">Find it for me</option>
      ${LANGUAGES.map((l) => `<option value="${l}">${names.of(l)}</option>`).join('')}</select></label>
    <label>Quality <select name="model"><option value="better">Better, 80 MB once</option><option value="quick">Quick, 45 MB once</option></select></label>
  </div>
  <div class="tool-work" hidden>
    <p class="tool-status" role="status"></p>
    <progress max="1"></progress>
    <button class="btn btn-ghost" type="button" data-do="stop">Stop</button>
  </div>
  <div class="tool-out" hidden>
    <div class="tool-tabs" role="group" aria-label="Format">
      ${Object.entries(FORMATS).map(([k, [label]]) => `<button type="button" data-show="${k}">${label}</button>`).join('')}</div>
    <textarea aria-label="Transcript" spellcheck="false" rows="10"></textarea>
    <div class="cta"><button class="btn btn-solid" type="button" data-do="save">Download</button>
      <button class="btn btn-ghost" type="button" data-do="copy">Copy</button>
      ${'names' in tool.dataset ? '<a class="btn btn-ghost" href="/hide-names" target="_blank" rel="opener">Hide names</a>' : ''}</div>
  </div>`;

const $ = (s) => tool.querySelector(s);
const area = $('textarea'), work = $('.tool-work'), out = $('.tool-out'), bar = $('progress'), input = $('input');
if (matchMedia('(pointer: coarse)').matches) { $('[name=model]').value = 'quick'; $('.tool-title').textContent = 'Add a recording'; }

function say(text, share) {
  $('.tool-status').textContent = text;
  bar.hidden = share === null;
  if (share === undefined) bar.removeAttribute('value'); else if (share !== null) bar.value = share;
}

function pick(format) {
  show = format;
  tool.querySelectorAll('[data-show]').forEach((b) => b.setAttribute('aria-pressed', b.dataset.show === format));
  area.value = texts[format] ?? '';
}

async function run(file) {
  if (running) return;
  running = true;
  name = file.name.replace(/\.[^.]+$/, '') || 'transcript';
  texts = {};
  work.hidden = false; out.hidden = true; $('[data-do=stop]').hidden = false; area.readOnly = true;
  tool.classList.add('busy');
  const began = Date.now(), model = $('[name=model]').value;
  let heard = 'en';
  try {
    const said = await transcribe(file, {
      language: $('[name=language]').value, model,
      on: ({ status, got, all, share, said: soFar, language }) => {
        if (status === 'reading') say(`Opening ${file.name}`);
        if (status === 'loading') say(got ? `Getting the speech model, ${Math.round(got / 1e6)} of ${Math.round(all / 1e6)} MB. Only the first time.` : 'Getting ready', got && got / all);
        if (status === 'writing') {
          heard = language;
          say(`Writing, ${Math.round(share * 100)}% done`, share);
          if (soFar.length) { out.hidden = false; area.value = txt(soFar); area.scrollTop = area.scrollHeight; }
        }
      },
    });
    if (!said.length) throw new Error('silent');
    for (const [k, [, write]] of Object.entries(FORMATS)) texts[k] = write(said);
    // The small model was made mostly from English, and it shows.
    const weak = model === 'quick' && heard !== 'en' ? ` Quick is weak in ${names.of(heard)}. Try Better for this one.` : '';
    say(`Done in ${clock((Date.now() - began) / 1000)}.${weak} Fix anything it misheard, then copy or download.`, null);
    out.hidden = false; area.readOnly = false;
    pick(show);
  } catch (e) {
    if (e.cause) console.error(e.cause);
    out.hidden = true;
    say(PROBLEMS[e.message] ?? PROBLEMS.engine, null);
  }
  finish();
}

function finish() { running = false; input.value = ''; $('[data-do=stop]').hidden = true; tool.classList.remove('busy'); }

input.addEventListener('change', () => input.files[0] && run(input.files[0]));
area.addEventListener('input', () => { texts[show] = area.value; });
['dragover', 'dragleave', 'drop'].forEach((type) => tool.addEventListener(type, (e) => {
  e.preventDefault();
  tool.classList.toggle('over', type === 'dragover');
  if (type === 'drop' && e.dataTransfer.files[0]) run(e.dataTransfer.files[0]);
}));

tool.addEventListener('click', async ({ target }) => {
  if (target.dataset.show) pick(target.dataset.show);
  const what = target.dataset.do;
  if (what === 'sample') run(new File([await (await fetch('assets/sample.m4a')).blob()], 'kennedy-1961.m4a'));
  if (what === 'stop') { stop(); work.hidden = true; finish(); }
  if (what === 'copy') {
    await navigator.clipboard.writeText(area.value);
    target.textContent = 'Copied'; setTimeout(() => { target.textContent = 'Copy'; }, 1500);
  }
  if (what === 'save') {
    const a = Object.assign(document.createElement('a'), { href: URL.createObjectURL(new Blob([area.value], { type: 'text/plain' })), download: `${name}.${show}` });
    a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
});
pick(show);

// On the interview page, "Hide names" opens /hide-names in a new tab, and that tab asks this one for the text. It goes
// from one tab to the other inside this browser, only to a page of this site, and nowhere else.
if ('names' in tool.dataset) {
  addEventListener('message', (e) => {
    if (e.origin === location.origin && e.data === 'echo: transcript?' && !running && !out.hidden) e.source?.postMessage({ transcript: area.value, name }, location.origin);
  });
}

// A paragraph written to be pasted somewhere else, like the wording for an ethics form, gets a Copy button.
document.querySelectorAll('[data-copy]').forEach((button) => {
  const words = button.textContent;
  button.hidden = false;
  button.addEventListener('click', async () => {
    await navigator.clipboard.writeText(document.getElementById(button.dataset.copy).textContent.trim());
    button.textContent = 'Copied'; setTimeout(() => { button.textContent = words; }, 1500);
  });
});
