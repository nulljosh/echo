// Hide Names, the part that is only text: find what looks like a name, swap each one for a stand-in, write the key.
// No browser, no network and no model, so web/names.test.mjs runs it in plain Node. hide-names.js puts it on the page.
// Nothing here builds a search pattern from what the person typed, and every step walks the words once, so a very long
// transcript can't hang the tab.

export const KINDS = { person: 'Person', place: 'Place', org: 'Organization', email: 'Email', phone: 'Phone', link: 'Link' };

const set = (words) => new Set(words.split(/\s+/).filter(Boolean));
// Ordinary words that get a capital now and then: at the start of something quoted, or because English always gives
// them one. A capital on these says nothing about a name.
const PLAIN = set(`a an the and or but nor so yet for of to in on at by with from into onto over under about after before
  during through between among against without within along across behind beyond near off out up down as if then than
  that this these those there here when where why how what which who whom whose while because since although though
  unless until once whether not no yes yeah yep nope ok okay oh ah uh um er hmm mm well right sure fine good great nice
  cool wow hey hi hello bye goodbye thanks thank please sorry excuse pardon welcome cheers dear
  i me my mine myself you your yours yourself we us our ours ourselves they them their theirs themselves he him his
  himself she her hers herself it its itself one ones someone somebody something anyone anybody anything everyone
  everybody everything nobody nothing none
  is am are was were be been being have has had having do does did doing done can could would shall should may might
  must let lets get got go going gone come came see saw look listen wait stop tell told say said says ask asked think
  thought know knew mean meant want wanted need needed like liked love loved try tried make made take took give gave
  put keep kept feel felt
  also just even still already always never sometimes often usually maybe perhaps probably possibly definitely
  absolutely exactly actually basically honestly literally obviously apparently clearly certainly really very quite
  rather too almost nearly only again ever anyway anyways however therefore otherwise instead meanwhile besides
  moreover furthermore nevertheless nonetheless thus hence indeed first second third firstly secondly finally lastly
  next last now today tomorrow yesterday tonight later soon recently currently eventually suddenly fortunately
  unfortunately hopefully generally specifically especially particularly
  all any both each every few many more most much several some such other another either neither enough less least
  lots plenty half whole zero two three four five six seven eight nine ten eleven twelve twenty thirty forty fifty
  hundred thousand million billion
  monday tuesday wednesday thursday friday saturday sunday january february march april june july august september
  october november december christmas easter halloween thanksgiving ramadan eid hanukkah diwali passover lent
  english french german spanish italian portuguese dutch russian chinese japanese korean arabic hindi urdu punjabi
  bengali tamil turkish greek polish ukrainian swedish norwegian danish finnish irish scottish welsh british american
  canadian australian mexican brazilian indian pakistani african asian european latin latino latina hispanic
  indigenous aboriginal native christian catholic protestant muslim islamic jewish hindu buddhist sikh mandarin
  cantonese vietnamese thai filipino tagalog persian hebrew swahili somali nigerian egyptian iranian iraqi syrian
  afghan israeli palestinian
  god jesus christ allah bible quran internet web wifi covid mum mom mommy mummy dad daddy papa mama grandma grandpa
  granny nana nan gran
  inaudible crosstalk laughs laughter laughing pause silence applause music unclear overlapping sighs coughs
  www http https com`);
// A word that opens questions ("Will you come?") and is also a common first name. Counted only right after a space.
const SOFT = set('will');
// Followed by a name, with a capital of their own: Dr Patel, Mrs Lee, Aunt Mary. Words that are also ordinary ones
// (General, Major, Father) are left out: "General Hospital" is not a person.
const TITLES = set(`dr mr mrs ms mx miss prof professor sir dame lord lady rev reverend fr sgt capt lt senator
  mayor councillor rabbi imam pastor aunt auntie uncle madame madam monsieur mme mlle herr frau señor señora sra`);
// Speaker labels that are a part someone plays, not a name.
const ROLES = set(`interviewer interviewee participant respondent researcher moderator facilitator speaker host guest
  narrator question answer note notes unknown male female man woman voice everyone student teacher doctor patient
  client therapist counsellor counselor parent child son daughter husband wife partner manager employee staff caller
  operator agent customer user admin audience crowd group panel chair int res par mod ivr ive resp part date time
  location place subject topic title transcript recording duration file audio video source tape section chapter
  example warning important summary background context present attendees re cc mailto tel ps nb eg ie update edit
  correction translation original start end total name age gender occupation role id code ref`);
const PARTICLES = set('de da del della der den di du la le van von bin ibn al el of');
const ORGS = set(`university college school academy institute hospital clinic church mosque temple synagogue company
  corporation corp inc ltd llc bank council committee department ministry agency foundation association society club
  union centre center group services systems`);
const PLACES = set(`street road avenue lane drive boulevard highway square city town village county province island
  lake river mountain mount valley bay beach park heights hills creek falls harbour harbor bridge station airport`);
// Endings a bare address such as sfu.ca can have. Left out on purpose: endings that are also short English words
// (it, no, at, in, me), because "stop.it" is a missing space far more often than a website.
const ENDINGS = set(`com org net edu gov io uk ca au nz ie de fr es nl ch se dk fi pl pt br mx jp cn kr sg za info
  app dev ai tv biz eu`);

/** Lower case, and one spelling for a letter that can be stored two ways (é as one character or as e plus an accent). */
const fold = (word) => { const low = word.toLowerCase(); return /[^\x00-\x7f]/.test(low) ? low.normalize('NFC') : low; };
/** What sits between two words, with any run of spaces or line breaks as one space and curly marks as straight ones. */
const between = (gap) => gap.replace(/\s+/g, ' ').replace(/[\u2018\u2019\u02bc]/g, "'").replace(/[\u2010-\u2013]/g, '-');

/** The text as words: where each one starts and ends, and its folded form. Everything else works from this. */
export function read(text) {
  const from = [], to = [], low = [], word = /[\p{L}\p{M}\p{N}]+/gu;
  for (let m; (m = word.exec(text));) { from.push(m.index); to.push(m.index + m[0].length); low.push(fold(m[0])); }
  return { text, from, to, low };
}

const capital = (doc, i) => { const c = doc.text[doc.from[i]]; return c !== c.toLowerCase(); };

/** A name as the words to look for, what has to sit between them, and any mark in front or behind ("+" on a phone). */
function parse(name) {
  const t = read(name), n = t.low.length;
  if (!n) return null;
  const gaps = [];
  for (let k = 1; k < n; k++) gaps.push(between(name.slice(t.to[k - 1], t.from[k])));
  return { words: t.low, gaps, lead: name.slice(0, t.from[0]).trim(), trail: name.slice(t.to[n - 1]).trim() };
}
const same = (p) => p.words.map((w, k) => w + (p.gaps[k] ?? '')).join('');
/** One spelling for a name however it was typed: "anna  SMITH" and "Anna Smith" are the same row. */
export const keyOf = (name) => { const p = parse(String(name)); return p ? same(p) : ''; };

/** Names filed under their first word, longest first, so "Sarah Smith" is tried before "Sarah". */
function table(names) {
  const by = new Map(), seen = new Set();
  names.forEach((name, n) => {
    const p = parse(String(name.text));
    if (!p || seen.has(same(p))) return;
    seen.add(same(p));
    if (!by.has(p.words[0])) by.set(p.words[0], []);
    by.get(p.words[0]).push({ ...p, n, caps: !!name.caps });
  });
  for (const list of by.values()) list.sort((a, b) => b.words.length - a.words.length);
  return by;
}

/** Does this name sit at word i? Whole words only, any capitals. */
function fits(doc, t, i) {
  const { low, from, to, text } = doc, n = t.words.length;
  if (i + n > low.length) return false;
  for (let k = 1; k < n; k++) if (low[i + k] !== t.words[k] || between(text.slice(to[i + k - 1], from[i + k])) !== t.gaps[k - 1]) return false;
  return true;
}

/** Swaps every ticked name for its stand-in, in one pass over the original, so a stand-in is never swapped again.
 *  names: [{ text, as, caps }]. `caps` leaves the lower-case word alone ("Will" goes, "will" stays).
 *  Gives the new text, the same text in pieces (odd pieces are stand-ins, for the preview), and the key. */
export function hide(doc, names) {
  const by = table(names), parts = [], places = names.map(() => 0), { low, from, to, text } = doc;
  let at = 0;
  for (let i = 0; i < low.length; i++) {
    const list = by.get(low[i]);
    if (!list) continue;
    const t = list.find((t) => fits(doc, t, i) && (!t.caps || capital(doc, i)));
    if (!t) continue;
    let start = from[i], end = to[i + t.words.length - 1];
    if (t.lead && start - t.lead.length >= at && text.startsWith(t.lead, start - t.lead.length)) start -= t.lead.length;
    if (t.trail && text.startsWith(t.trail, end)) end += t.trail.length;
    parts.push(text.slice(at, start), String(names[t.n].as));
    at = end; places[t.n]++; i += t.words.length - 1;
  }
  parts.push(text.slice(at));
  const key = names.map((name, n) => ({ as: String(name.as), was: String(name.text), places: places[n] })).filter((k) => k.places);
  return { text: parts.join(''), parts, key };
}

/** How often each name is in the text, and how many of those are in lower case. One pass for the whole list.
 *  `skip` marks words to pass over: the "anna" inside an email address is not a mention of Anna. */
export function tally(doc, names, skip) {
  const by = table(names.map((text) => ({ text }))), out = names.map(() => ({ all: 0, lower: 0 }));
  for (let i = 0; i < doc.low.length; i++) {
    if (skip?.[i]) continue;
    for (const t of by.get(doc.low[i]) ?? []) {
      if (!fits(doc, t, i)) continue;
      out[t.n].all++;
      if (!capital(doc, i)) out[t.n].lower++;
    }
  }
  return out;
}

/** The key as lines to keep: Person 1 = Anna Kowalski (3 places) */
export function keyText(key) {
  const order = (a, b) => a.as.localeCompare(b.as, 'en', { numeric: true }) || b.places - a.places;
  return key.slice().sort(order).map((k) => `${k.as} = ${k.was} (${k.places} ${k.places === 1 ? 'place' : 'places'})`).join('\n');
}

/** Stand-ins the text already uses ("Person 2" from an earlier pass), so a new one never reuses them. */
export function taken(doc) {
  const kinds = new Set(Object.values(KINDS).map((k) => k.toLowerCase())), out = new Set();
  for (let i = 0; i + 1 < doc.low.length; i++) {
    if (kinds.has(doc.low[i]) && /^\d+$/.test(doc.low[i + 1]) && between(doc.text.slice(doc.to[i], doc.from[i + 1])) === ' ') out.add(`${doc.low[i]} ${doc.low[i + 1]}`);
  }
  return out;
}

/** Gives each ticked row with no stand-in the next free one for its kind. Rows in one group (Anna Kowalski, Anna,
 *  Kowalski) share theirs. Rows keep what they have, so a key saved earlier stays right. */
export function label(rows, reserved = new Set()) {
  const used = new Set(reserved), next = {}, groups = new Map();
  for (const r of rows) {
    if (!r.on || !r.as) continue;
    used.add(r.as.toLowerCase());
    if (r.group && !groups.has(`${r.kind} ${r.group}`)) groups.set(`${r.kind} ${r.group}`, r.as);
  }
  for (const r of rows) {
    if (!r.on || r.as) continue;
    const mates = r.group ? `${r.kind} ${r.group}` : null;
    if (mates && groups.has(mates)) { r.as = groups.get(mates); continue; }
    let n = next[r.kind] ?? 1; // every number below this one is taken, so a long list is still one pass
    while (used.has(`${KINDS[r.kind]} ${n}`.toLowerCase())) n++;
    next[r.kind] = n + 1;
    r.as = `${KINDS[r.kind]} ${n}`;
    used.add(r.as.toLowerCase());
    if (mates) groups.set(mates, r.as);
  }
  return rows;
}

const OPEN = '([{<"\'\u201c\u2018\u00ab', CLOSE = '.,;:!?)]}>"\'\u201d\u2019\u00bb';
const hostOk = (host) => host.split('.').every((l) => /^[a-z0-9-]{1,63}$/.test(l));

/** Is this run of characters a web address? With http or www any ending will do, bare it needs a known one. */
function isLink(chunk) {
  const low = chunk.toLowerCase(), bare = !/^(https?:\/\/|www\.)/.test(low);
  const host = low.replace(/^https?:\/\//, '').split(/[/?#]/, 1)[0].replace(/:\d{1,5}$/, ''), labels = host.split('.');
  if (labels.length < 2 || !hostOk(host)) return false;
  const end = labels[labels.length - 1];
  return bare ? ENDINGS.has(end) && labels[0].length > 1 : /^[a-z]{2,}$/.test(end);
}

/** Emails and web addresses, by their shape. Looks at one run of non-space characters at a time. */
function addresses(text, found) {
  const run = /\S+/g;
  for (let m; (m = run.exec(text));) {
    let s = m.index, e = s + m[0].length;
    if (e - s > 2000) continue; // not an address, and not worth the time
    while (s < e && OPEN.includes(text[s])) s++;
    while (e > s && CLOSE.includes(text[e - 1])) e--;
    if (e - s < 4) continue;
    const chunk = text.slice(s, e);
    let mail = false;
    for (let at = chunk.indexOf('@'); at > 0; at = chunk.indexOf('@', at + 1)) {
      let a = at, b = at + 1;
      while (a > 0 && /[\w.%+-]/.test(chunk[a - 1])) a--;
      while (b < chunk.length && /[A-Za-z0-9.-]/.test(chunk[b])) b++;
      while (b > at + 1 && /[.-]/.test(chunk[b - 1])) b--;
      while (a < at && chunk[a] === '.') a++;
      const host = chunk.slice(at + 1, b).toLowerCase();
      if (a < at && host.includes('.') && hostOk(host) && /^[a-z]{2,}$/.test(host.slice(host.lastIndexOf('.') + 1))) { found.push({ kind: 'email', from: s + a, to: s + b }); mail = true; }
    }
    if (!mail && isLink(chunk)) found.push({ kind: 'link', from: s, to: e });
  }
}

/** Phone numbers: groups of digits with only a space, dot, hyphen or bracket between them, 7 to 15 digits in all.
 *  Dates, years and decimals are left out, and so is a short run held together by spaces alone ("2000 3000 people"). */
function phones(doc, masked, found) {
  const { text, from, to, low } = doc, digits = (i) => i < low.length && !masked[i] && /^\d+$/.test(low[i]);
  const year = (g) => g.length === 4 && g > '1899' && g < '2101';
  for (let i = 0; i < low.length; i++) {
    if (!digits(i)) continue;
    let j = i, count = low[i].length;
    const gaps = [];
    while (digits(j + 1)) {
      const gap = text.slice(to[j], from[j + 1]), next = low[j + 1].length;
      if (!/^(?:[ \u00a0]|[.-]|\) ?|\)-|[ \u00a0]?\(|[ \u00a0]-[ \u00a0])$/.test(gap) || count + next > 15) break;
      if (count >= 10 && next >= 3 && !/[.()-]/.test(gap)) break; // a whole number already, and another one starting
      gaps.push(gap.trim() || ' '); count += next; j++;
    }
    const groups = low.slice(i, j + 1), s0 = from[i];
    const plus = text[s0 - 1] === '+' || (text[s0 - 1] === '(' && text[s0 - 2] === '+');
    const date = groups.length === 3 && gaps.every((g) => g === '-' || g === '.') && (year(groups[0]) || year(groups[2])) && groups.every((g) => g.length <= 2 || year(g));
    const spaced = gaps.every((g) => g === ' '); // nothing but spaces holds it together
    const shaped = plus || groups.some((g) => g.length >= 3) || (count >= 10 && groups.every((g) => g.length === 2));
    const ok = count >= 7 && count <= 15 && shaped && !groups.every(year) && !date && !(groups.length === 2 && gaps[0] === '.') && (plus || !spaced || count >= 10);
    if (ok) {
      let s = s0, e = to[j];
      if (text[s - 1] === '(') s--;
      if (text[s - 1] === '+') s--;
      const inside = text.slice(s, e);
      if (text[e] === ')' && inside.split('(').length > inside.split(')').length) e++;
      found.push({ kind: 'phone', from: s, to: e });
    }
    i = j;
  }
}

/** What to offer to hide: emails, phone numbers and web addresses by their shape, and words that look like names.
 *  A name is a guess from spelling and position. `on` marks the ones worth ticking for the person:
 *  shapes, a name after a title or after "my name is", and a speaker label seen twice. */
export function find(doc) {
  const { text, from, to, low } = doc, n = low.length, masked = new Uint8Array(n), shapes = [];
  const first = (at) => { let a = 0, b = n; while (a < b) { const mid = (a + b) >> 1; if (from[mid] < at) a = mid + 1; else b = mid; } return a; };
  const mask = (list) => { for (const f of list) for (let i = first(f.from); i < n && to[i] <= f.to; i++) masked[i] = 1; };
  addresses(text, shapes); mask(shapes);
  const calls = []; phones(doc, masked, calls); mask(calls);

  const raw = (i) => text.slice(from[i], to[i]);
  const gap = (i) => (i > 0 ? text.slice(to[i - 1], from[i]) : '\n'); // what comes before word i
  const cap = (i) => { const w = raw(i); return capital(doc, i) && (w.length === 1 || w !== w.toUpperCase()); };
  const loud = (i) => { const w = raw(i); return w.length > 1 && w === w.toUpperCase() && w !== low[i]; }; // ANNA
  const plain = (i) => PLAIN.has(low[i]) || TITLES.has(low[i]);
  const word = (i) => i < n && !masked[i] && low[i].length > 1 && !plain(i) && !/\d/.test(low[i]);
  const name = (i) => word(i) && cap(i);
  const quote = (g) => g === "'" || g === '\u2019';
  // O'Brien and D'Angelo start with a letter or two and an apostrophe
  const starts = (i) => name(i) || (i + 1 < n && !masked[i] && cap(i) && low[i].length <= 2 && !PLAIN.has(low[i]) && quote(gap(i + 1)) && name(i + 1));
  /** The last word of the name that starts at i: Sarah Smith, Jean-Luc, Ludwig van Beethoven, University of Leeds. */
  const grow = (i) => {
    let j = i;
    while (j - i < 4) {
      const g = j + 1 < n ? gap(j + 1) : '';
      if (name(j + 1) && (g === ' ' || g === '-' || (quote(g) && low[j].length <= 2))) j++;
      else if (g === ' ' && j + 2 < n && PARTICLES.has(low[j + 1]) && !capital(doc, j + 1) && gap(j + 2) === ' ' && name(j + 2)) j += 2;
      else break;
    }
    return j;
  };
  const lower = new Set(); // every word the text also has in lower case
  for (let i = 0; i < n; i++) if (!capital(doc, i)) lower.add(low[i]);

  const names = new Map();
  const note = (i, j, why, hint) => {
    const shown = between(text.slice(from[i], to[j])), key = keyOf(shown);
    let c = names.get(key);
    if (!c) names.set(key, c = { text: shown, key, words: low.slice(i, j + 1), capital: 0, sure: 0, label: 0, where: 0, why, at: from[i] });
    else if (c.text === c.text.toUpperCase() && shown !== shown.toUpperCase()) c.text = shown; // prefer Anna to ANNA
    if (why === 'label') c.label++; else if (why === 'capital') c.capital++; else c.sure++;
    if (hint) c.where++;
    if (['label', 'title', 'intro', 'capital'].indexOf(why) < ['label', 'title', 'intro', 'capital'].indexOf(c.why)) c.why = why;
  };

  for (let i = 0; i < n; i++) {
    if (masked[i]) continue;
    const before = gap(i);
    // A speaker label: the first words on a line, then a colon. "Anna:", "[00:12] Dr Smith:"
    if (before.includes('\n')) {
      let a = i;
      while (a < n && /^\d+$/.test(low[a]) && !text.slice(to[a], from[a + 1] ?? text.length).includes('\n')) a++; // a time code
      let b = a;
      while (b < n && b - a < 4 && text[to[b]] !== ':' && [' ', '. ', '-'].includes(text.slice(to[b], from[b + 1] ?? to[b]))) b++; // same line only
      const after = text[to[b] + 1];
      if (b < n && b - a < 4 && text[to[b]] === ':' && (after === undefined || /\s|\*/.test(after))) {
        let s = a;
        while (s < b && TITLES.has(low[s])) s++; // "Dr Smith:" is Smith
        const all = low.slice(s, b + 1), fine = all.every((w, k) => !masked[s + k] && w.length > 1 && !/\d/.test(w) && capital(doc, s + k));
        if (fine && !all.every((w) => PLAIN.has(w) || ROLES.has(w) || TITLES.has(w)) && !ROLES.has(all[all.length - 1])) note(s, b, 'label');
        i = b; continue;
      }
    }
    // After a title: Dr Patel, Mrs. Lee, Aunt Mary
    if (TITLES.has(low[i]) && capital(doc, i) && i + 1 < n && (gap(i + 1) === ' ' || gap(i + 1) === '. ') && starts(i + 1)) {
      const j = grow(i + 1); note(i + 1, j, 'title'); i = j; continue;
    }
    // Said outright: my name is Anna, her name's Priya, call me Sam
    const said = i + 2 < n && gap(i + 1) === ' ' && gap(i + 2) === ' ' && ((low[i] === 'name' && low[i + 1] === 'is') || (low[i] === 'call' && low[i + 1] === 'me'));
    const short = i + 2 < n && low[i] === 'name' && quote(gap(i + 1)) && low[i + 1] === 's' && gap(i + 2) === ' ';
    if ((said || short) && starts(i + 2)) { const j = grow(i + 2); note(i + 2, j, 'intro'); i = j; continue; }
    // A capital in the middle of a sentence
    const mid = before === ' ' || (before === ', ' && !SOFT.has(low[i]));
    if (mid && starts(i)) {
      const j = grow(i);
      // "Sarah Smith told me": the first name opens the sentence, the second gives it away
      const back = i > 0 && before === ' ' && name(i - 1) && !lower.has(low[i - 1]) && !SOFT.has(low[i - 1]) && !low[i - 1].endsWith('ly') && !/^(?: |, )$/.test(gap(i - 1));
      note(back ? i - 1 : i, j, 'capital', i > 0 && before === ' ' && (low[i - 1] === 'in' || low[i - 1] === 'near'));
      i = j;
    }
  }

  // A full name is also said in halves. Offer "Anna" and "Kowalski" with "Anna Kowalski", under the same stand-in.
  const list = [...names.values()];
  const person = (c) => !c.words.some((w) => ORGS.has(w) || PLACES.has(w)) && !(c.where && c.where * 2 >= c.capital && !c.sure && !c.label);
  for (const c of list) {
    c.kind = person(c) ? 'person' : c.words.some((w) => ORGS.has(w)) ? 'org' : 'place';
    c.on = c.sure > 0 || c.label > 1;
  }
  const whole = list.filter((c) => c.words.length > 1 && c.kind === 'person'), halves = new Map();
  for (const c of whole) {
    for (const w of new Set(c.words)) {
      if (w.length < 2 || PLAIN.has(w) || TITLES.has(w) || PARTICLES.has(w)) continue;
      if (!halves.has(w)) halves.set(w, []);
      halves.get(w).push(c);
    }
  }
  for (const [w, parents] of halves) {
    const parent = parents[0], at = parent.words.indexOf(w), shown = read(parent.text);
    let c = names.get(w);
    if (!c) { c = { text: parent.text.slice(shown.from[at], shown.to[at]), key: w, words: [w], capital: 0, sure: 0, label: 0, where: 0, why: 'part', at: parent.at, kind: 'person', on: false, half: parents }; names.set(w, c); list.push(c); }
    if (parents.length > 1) continue; // two people share this half, so it can't follow either
    Object.assign(c, { group: parent.key, of: parent.text });
    parent.group = parent.key;
    if (parent.on || c.on) parent.on = c.on = true; // sure of one, so tick the other: "Anna:" and "Anna Kowalski"
  }

  const counts = tally(doc, list.map((c) => c.text), masked);
  list.forEach((c, k) => { c.all = counts[k].all; });
  const out = [];
  list.forEach((c, k) => {
    const { all, lower: small } = counts[k];
    // a half that only ever comes inside the full name is not worth a row
    if (c.half && all <= c.half.reduce((sum, p) => sum + p.all, 0)) return;
    const single = c.words.length === 1;
    out.push({ text: c.text, kind: c.kind, on: c.on, why: c.why, of: c.of ?? null, group: c.group ?? null, count: all, lower: single ? small : 0, caps: single && small > 0 && (PLAIN.has(c.key) || SOFT.has(c.key)), at: c.at });
  });
  out.sort((a, b) => b.on - a.on || b.count - a.count || a.at - b.at);

  const seen = new Set(), front = [];
  for (const f of [...shapes, ...calls].sort((a, b) => a.from - b.from)) {
    const shown = text.slice(f.from, f.to), key = keyOf(shown);
    if (!key || seen.has(key)) continue;
    seen.add(key);
    front.push({ text: shown, kind: f.kind, on: true, why: f.kind, of: null, group: null, count: 0, lower: 0, caps: false, at: f.from });
  }
  tally(doc, front.map((f) => f.text)).forEach((c, k) => { front[k].count = c.all; });
  return [...front, ...out];
}

/** Is the word an ordinary one, so that adding it as a name should leave the lower-case word alone? */
export const ordinary = (name) => { const key = keyOf(name); return PLAIN.has(key) || SOFT.has(key); };
