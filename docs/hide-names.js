// Hide Names on /hide-names: the page around names.js. What someone pastes is read into memory and shown again as
// plain text nodes, never as markup. Nothing in this file keeps it, and nothing in this file can send it anywhere.
import { KINDS, read, find, hide, tally, label, taken, keyText, keyOf, ordinary } from './names.js';

const SAMPLE = `Interviewer: Thanks for making the time. Can you say who you are and what you do?

Anna: Sure. My name is Anna Kowalski and I'm a midwife at Northgate Hospital in Kelowna. I've been there since 2014.

Interviewer: Who do you work with most?

Anna: Mostly Dr. Patel. Priya trained me, really. Anna's first year was rough, she used to say. And there is Sam, who runs the night shift.

Interviewer: How can people reach you about the study?

Anna: Email is best, anna.kowalski@example.com, or call 250-555-0142. The unit's page is northgate.example.org/maternity.`;
const WHY = { email: 'email address', phone: 'phone number', link: 'web address', label: 'speaker label', title: 'after a title', intro: 'given as a name', capital: 'has a capital', mine: 'added by you' };
const ROWS = 200, CHUNK = 20000; // rows and characters drawn at a time, so a huge transcript stays quick

const tool = document.querySelector('.tool.names'), $ = (s) => tool.querySelector(s);
const box = $('textarea'), list = $('.names-list'), view = $('.names-view'), file = $('input[type=file]');
const plural = (n, one, many = `${one}s`) => `${n.toLocaleString('en')} ${n === 1 ? one : many}`;
/** A new element. Text goes in as text, so nothing pasted can turn into markup. */
const el = (tag, cls, text, attrs = {}) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  return e;
};

let doc = read(''), rows = [], reserved = new Set(), result = hide(doc, []), show = 'text', shown = ROWS, name = 'transcript';
let later, soon = 0, drawn = { part: 0, off: 0, chars: 0 }; // later: the text settling, soon: the preview catching up
const note = $('[data-say=in]'), STAYS = note.textContent, READING = 'Reading a long transcript. One moment.';

/** The list keeps what the person chose when the text changes under it. */
function merge(found) {
  const old = new Map(rows.map((r) => [r.key, r])), next = [];
  for (const f of found) {
    const key = keyOf(f.text), was = old.get(key), r = { ...f, key, as: '', own: false, mine: false, touched: false };
    if (was?.touched) Object.assign(r, { on: was.on, kind: was.kind, caps: was.caps, touched: true });
    if (was && r.on && was.as) Object.assign(r, { as: was.as, own: was.own });
    old.delete(key);
    next.push(r);
  }
  const mine = [...old.values()].filter((r) => r.mine);
  tally(doc, mine.map((r) => r.text)).forEach((c, k) => Object.assign(mine[k], { count: c.all, lower: c.lower }));
  rows = label([...mine, ...next], reserved);
}

/** One row: a tick, the name and why it is here, and for a ticked row its kind and stand-in. */
function row(r, i) {
  const li = el('li', 'names-row'), pick = el('label', 'names-pick');
  li.dataset.i = i;
  pick.append(el('input', '', null, { type: 'checkbox', 'data-do': 'pick' }), el('span', 'names-text', r.text), el('span', 'names-why'));
  const set = el('div', 'names-set'), kind = el('select', '', null, { 'data-do': 'kind', 'aria-label': `What ${r.text} is` });
  for (const [k, shownAs] of Object.entries(KINDS)) kind.append(el('option', '', shownAs, { value: k }));
  set.append(kind, el('input', '', null, { type: 'text', 'data-do': 'as', 'aria-label': `Stand-in for ${r.text}`, autocomplete: 'off', spellcheck: 'false', maxlength: '60' }));
  if (r.mine) set.append(el('button', 'names-drop', 'Remove', { type: 'button', 'data-do': 'drop', 'aria-label': `Remove ${r.text}` }));
  const caps = el('label', 'names-caps');
  caps.append(el('input', '', null, { type: 'checkbox', 'data-do': 'caps' }), el('span'));
  li.append(pick, set, caps);
  paint(li, r);
  return li;
}

/** Make a row on the page match its state, without rebuilding it. */
function paint(li, r) {
  const q = (s) => li.querySelector(s), as = q('[data-do=as]');
  li.classList.toggle('on', r.on);
  q('[data-do=pick]').checked = r.on;
  q('.names-why').textContent = `${r.why === 'part' ? `part of ${r.of}` : WHY[r.why]} \u00b7 ${r.count ? plural(r.count, 'place') : 'not in the text'}`;
  q('.names-set').hidden = !r.on;
  q('[data-do=kind]').value = r.kind;
  if (document.activeElement !== as) as.value = r.as;
  q('.names-caps').hidden = !r.on || !r.lower;
  q('[data-do=caps]').checked = r.caps;
  q('.names-caps span').textContent = `Leave \u201c${r.text.toLowerCase()}\u201d alone where it has no capital (${plural(r.lower, 'place')})`;
}

function drawList() {
  list.textContent = '';
  list.append(...rows.slice(0, shown).map(row));
  const shapes = rows.filter((r) => ['email', 'phone', 'link'].includes(r.why)).length, guesses = rows.filter((r) => !r.mine).length - shapes;
  $('[data-say=found]').textContent = !rows.length ? 'Nothing here looks like a name to Echo. Add the names yourself below.'
    : `Found ${plural(shapes, 'email, phone number or web address', 'emails, phone numbers and web addresses')} and ${plural(guesses, 'likely name')}. Echo ticked the ones it is surest of. Go through the rest, and add any name it missed.`;
  list.hidden = !rows.length;
  $('.names-all').hidden = rows.length < 2;
  $('[data-do=rows]').hidden = rows.length <= shown;
  $('[data-do=rows]').textContent = `Show ${Math.min(ROWS, rows.length - shown)} more`;
}

/** Swap the names and show the result. Only the first part is drawn; the rest comes as the person scrolls. */
function apply() {
  clearTimeout(soon); soon = 0;
  if (note.textContent === READING) note.textContent = STAYS;
  result = hide(doc, rows.filter((r) => r.on).map((r) => ({ text: r.text, as: r.as, caps: r.caps })));
  const places = result.parts.length >> 1, used = new Set(result.key.map((k) => k.as)).size;
  $('.tool-status').textContent = places ? `Changed ${plural(places, 'place')}, using ${plural(used, 'stand-in')}.` : 'Nothing is hidden yet. Tick a name above.';
  draw(Math.min(drawn.chars, 10 * CHUNK));
}

function draw(keep = 0) {
  const top = view.scrollTop;
  view.textContent = '';
  drawn = { part: 0, off: 0, chars: 0 };
  tool.querySelectorAll('[data-show]').forEach((b) => b.setAttribute('aria-pressed', b.dataset.show === show));
  $('[data-do=save]').textContent = show === 'key' ? 'Download key' : 'Download transcript';
  $('[data-do=copy]').textContent = show === 'key' ? 'Copy key' : 'Copy transcript';
  if (show === 'key') {
    view.textContent = keyText(result.key) || 'Nothing is hidden yet, so the key is empty.';
    $('[data-do=rest]').hidden = true;
    return;
  }
  more(Math.max(CHUNK, keep));
  view.scrollTop = top;
}

/** Draw the next stretch of the result: plain text as text, each stand-in in a <mark>. */
function more(size = CHUNK) {
  const { parts } = result, piece = document.createDocumentFragment();
  let room = size;
  while (room > 0 && drawn.part < parts.length) {
    const p = parts[drawn.part];
    if (drawn.part % 2) { piece.append(el('mark', p.length > 24 ? 'long' : '', p)); drawn.part++; room -= p.length; drawn.chars += p.length; continue; }
    let end = Math.min(p.length, drawn.off + room);
    if (end < p.length && p.charCodeAt(end - 1) >= 0xd800 && p.charCodeAt(end - 1) <= 0xdbff) end++; // never split one character in two
    piece.append(p.slice(drawn.off, end));
    room -= end - drawn.off; drawn.chars += end - drawn.off; drawn.off = end;
    if (end >= p.length) { drawn.part++; drawn.off = 0; }
  }
  view.append(piece);
  $('[data-do=rest]').hidden = drawn.part >= parts.length;
}

/** The text changed: read it again, look for names again, and keep the person's choices. A long text gets a breath
 *  between finding the names and swapping them, so the tab is never held for long. `now` is for when the result is
 *  needed this instant, such as a press on Download. */
function changed(now) {
  clearTimeout(later);
  const text = box.value, any = /\S/.test(text);
  if (text !== doc.text) { doc = read(text); reserved = taken(doc); merge(any ? find(doc) : []); shown = ROWS; drawn.chars = 0; view.scrollTop = 0; }
  for (const part of ['.names-choose', '.tool-out', '.names-done', '[data-do=clear]']) $(part).hidden = !any;
  $('[data-do=sample]').hidden = any; // the sample would wipe out their own text
  drawList();
  if (now || doc.low.length < 20000) return apply();
  $('.tool-status').textContent = 'Working through a long transcript.';
  clearTimeout(soon); soon = setTimeout(apply, 0);
}
/** Catch up before anything is added, copied or saved: with text typed a moment ago, and with a preview still due. */
function settle() { if (box.value !== doc.text) changed(true); else if (soon) apply(); }

function fill(text, called, say = STAYS) {
  box.value = text; name = called || 'transcript';
  note.textContent = say;
  changed();
}

async function open(f) {
  if (!f) return;
  file.value = ''; // so the same file can be chosen again
  const plainText = f.type.startsWith('text/') || /\.(txt|text|md|srt|vtt|csv)$/i.test(f.name);
  if (!plainText) return fill(box.value, name, 'That is not a plain text file. Open the document, copy the text and paste it here.');
  if (f.size > 1e7) return fill(box.value, name, 'That file is over 10 MB. Split it in two first.');
  fill(await f.text(), f.name.replace(/\.[^.]+$/, ''));
}

const state = (target) => { const li = target.closest('.names-row'); return li ? [rows[li.dataset.i], li] : []; };
const each = (fn) => { list.querySelectorAll('.names-row').forEach((li) => fn(rows[li.dataset.i], li)); };

// Typing waits for a pause before the list and the preview are worked out again, longer when the text is long.
box.addEventListener('input', () => {
  const long = box.textLength > 200000;
  note.textContent = long ? READING : STAYS;
  clearTimeout(later); later = setTimeout(changed, long ? 600 : 200);
});
file.addEventListener('change', () => open(file.files[0]));
['dragover', 'dragleave', 'drop'].forEach((type) => tool.addEventListener(type, (e) => {
  if (![...(e.dataTransfer?.types ?? [])].includes('Files')) return; // dragged text goes into the box as usual
  e.preventDefault();
  tool.classList.toggle('over', type === 'dragover');
  if (type === 'drop') open(e.dataTransfer.files[0]);
}));

list.addEventListener('change', ({ target }) => {
  const [r, li] = state(target), what = target.dataset.do;
  if (!r) return;
  if (what === 'as') { target.value = r.as; return; }
  r.touched = true;
  if (what === 'pick') { r.on = target.checked; if (!r.on && !r.own) r.as = ''; }
  if (what === 'kind') { r.kind = target.value; r.as = ''; r.own = false; }
  if (what === 'caps') r.caps = target.checked;
  label(rows, reserved);
  paint(li, r);
  apply();
});

list.addEventListener('input', ({ target }) => {
  const [r] = state(target);
  if (!r || target.dataset.do !== 'as') return;
  const was = r.as, typed = target.value.trim();
  r.as = typed; r.own = !!typed; r.touched = true;
  // the halves of one name move together: rename Anna Kowalski and Anna follows
  if (r.group && typed) for (const o of rows) if (o !== r && o.group === r.group && o.on && o.as === was) Object.assign(o, { as: typed, own: true, touched: true });
  label(rows, reserved);
  each((o, li) => { if (o !== r && o.on) paint(li, o); });
  clearTimeout(soon); soon = setTimeout(apply, 250); // the preview follows when the typing pauses, not on every letter
});

$('.names-add').addEventListener('submit', (e) => {
  e.preventDefault();
  settle();
  const field = e.target.elements.name, added = [];
  // several at once is fine: Priya, Tom
  for (const text of field.value.split(/[,;\n]+/).map((t) => t.trim().slice(0, 200)).filter(keyOf)) {
    const key = keyOf(text), had = rows.find((r) => r.key === key) ?? added.find((r) => r.key === key);
    if (had) { Object.assign(had, { on: true, touched: true }); continue; }
    const [{ all, lower }] = tally(doc, [text]), single = read(text).low.length === 1;
    added.push({ text, key, kind: 'person', on: true, as: '', own: false, mine: true, touched: true, why: 'mine', of: null, group: null, count: all, lower: single ? lower : 0, caps: single && lower > 0 && ordinary(text) });
  }
  field.value = '';
  rows = label([...added, ...rows], reserved);
  drawList();
  list.scrollTop = 0;
  apply();
});

view.addEventListener('scroll', () => { if (show === 'text' && view.scrollTop + view.clientHeight > view.scrollHeight - 800) more(); }, { passive: true });

tool.addEventListener('click', async ({ target, detail }) => {
  const what = target.dataset.do, gone = what === 'drop' && state(target)[0];
  if (target.dataset.show || ['all', 'none', 'rows', 'rest', 'drop', 'copy', 'save'].includes(what)) settle(); // what is saved is what is on the page now
  if (target.dataset.show) { show = target.dataset.show; drawn.chars = 0; view.scrollTop = 0; draw(); }
  if (what === 'sample') fill(SAMPLE, 'sample');
  // Clear takes the sample button's place, so the second half of a double click on "Try a sample" is not a Clear
  if (what === 'clear' && detail < 2) { rows = []; fill('', 'transcript'); box.focus(); }
  if (what === 'all' || what === 'none') {
    for (const r of rows) { r.on = what === 'all'; r.touched = true; if (!r.on && !r.own) r.as = ''; }
    label(rows, reserved); drawList(); apply();
  }
  if (what === 'rows') { shown += ROWS; drawList(); }
  if (what === 'rest') more();
  if (gone) { rows = rows.filter((r) => r !== gone); drawList(); apply(); }
  const whole = show === 'key' ? keyText(result.key) : result.text;
  if (what === 'copy') {
    await navigator.clipboard.writeText(whole);
    target.textContent = 'Copied'; setTimeout(() => { target.textContent = show === 'key' ? 'Copy key' : 'Copy transcript'; }, 1500);
  }
  if (what === 'save') {
    const a = Object.assign(document.createElement('a'), { href: URL.createObjectURL(new Blob([whole, '\n'], { type: 'text/plain' })), download: `${name}-${show === 'key' ? 'key' : 'names-hidden'}.txt` });
    a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
});

// Opened from the transcriber's "Hide names" button: ask that tab for its text. It crosses from one tab to the other
// inside this browser, and only between pages of this site.
if (window.opener) {
  addEventListener('message', (e) => {
    if (e.origin !== location.origin || e.source !== window.opener || typeof e.data?.transcript !== 'string') return;
    fill(e.data.transcript, String(e.data.name || 'transcript'), 'Brought over from the transcriber in your other tab. It never left this device.');
  });
  try { window.opener.postMessage('echo: transcript?', location.origin); } catch { /* the other tab is not ours */ }
}

$('.names-body').hidden = false;
changed();
