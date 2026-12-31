import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { read, find, hide, tally, label, taken, keyText, keyOf, ordinary } from '../docs/names.js';

/** Hide these names in this text: { Anna: 'Person 1' } */
const swap = (text, names, extra = {}) => hide(read(text), Object.entries(names).map(([was, as]) => ({ text: was, as, ...extra })));
const offered = (text) => Object.fromEntries(find(read(text)).map((f) => [f.text, f]));

test('whole words only: Ann is not in Annual, Sam is not in Samantha', () => {
  const { text, key } = swap('Ann wrote the Annual report. Sam asked Samantha, and Samantha asked Ann. Annual, annually, Sams.', { Ann: 'Person 1', Sam: 'Person 2' });
  assert.equal(text, 'Person 1 wrote the Annual report. Person 2 asked Samantha, and Samantha asked Person 1. Annual, annually, Sams.');
  assert.deepEqual(key, [{ as: 'Person 1', was: 'Ann', places: 2 }, { as: 'Person 2', was: 'Sam', places: 1 }]);
});

test('the longer name wins where both fit, and the shorter one is still caught alone', () => {
  const { text } = swap('Sarah Smith called. Sarah said Smith was late. Sarah\n  Smith again.', { Sarah: 'Person 1', 'Sarah Smith': 'Person 2' });
  assert.equal(text, 'Person 2 called. Person 1 said Smith was late. Person 2 again.');
});

test('possessives keep their ending, straight or curly', () => {
  assert.equal(swap("Anna's car, Anna\u2019s bike, Chris' hat and Chris's coat.", { Anna: 'Person 1', Chris: 'Person 2' }).text,
    "Person 1's car, Person 1\u2019s bike, Person 2' hat and Person 2's coat.");
});

test('any capitals', () => {
  assert.equal(swap('ANNA, anna, Anna and aNNa. Not Annabel.', { anna: 'Person 1' }).text, 'Person 1, Person 1, Person 1 and Person 1. Not Annabel.');
  assert.equal(swap('We saw sarah SMITH.', { 'Sarah Smith': 'Person 1' }).text, 'We saw Person 1.');
});

test('a name that is also a word can keep the lower-case word', () => {
  const text = 'I will ask Will if Will will come. WILL!';
  assert.equal(swap(text, { Will: 'Person 1' }).text, 'I Person 1 ask Person 1 if Person 1 Person 1 come. Person 1!');
  assert.equal(swap(text, { Will: 'Person 1' }, { caps: true }).text, 'I will ask Person 1 if Person 1 will come. Person 1!');
  assert.deepEqual(tally(read(text), ['Will']), [{ all: 5, lower: 2 }]);
  assert.ok(ordinary('Will') && ordinary('may') && !ordinary('Anna'));
});

test('a stand-in is never swapped again', () => {
  // "Person" and "1" are names to hide here too, and one stand-in is another row's name
  const names = [{ text: 'Anna', as: 'Person 1' }, { text: 'Person', as: 'Place 2' }, { text: '1', as: 'X' }, { text: 'Sam', as: 'Anna' }, { text: 'Kim', as: 'Sam' }];
  const { text, key } = hide(read('Anna met a Person at 1 with Sam and Kim.'), names);
  assert.equal(text, 'Person 1 met a Place 2 at X with Anna and Sam.');
  assert.deepEqual(key.map((k) => k.places), [1, 1, 1, 1, 1]);
});

test('names with accents, hyphens and apostrophes', () => {
  assert.equal(swap("Jos\u00e9 met Zo\u00eb, O'Brien and Jean-Luc. Jose was not there.", { 'Jos\u00e9': 'P1', 'Zo\u00eb': 'P2', "O'Brien": 'P3', 'Jean-Luc': 'P4' }).text,
    'P1 met P2, P3 and P4. Jose was not there.');
  // the same letter stored two ways: one character, or e and a joining accent
  assert.equal(swap('Jose\u0301 and JOS\u00c9', { 'Jos\u00e9': 'P1' }).text, 'P1 and P1');
  assert.equal(swap('O\u2019Brien', { "O'Brien": 'P3' }).text, 'P3');
  assert.equal(keyOf('  anna   SMITH '), keyOf('Anna Smith'));
});

test('emails, phone numbers and web addresses are found by their shape', () => {
  const text = 'Write to anna.smith+work@uni.example.ac.uk or <sam@example.com>. Call +1 (604) 555-0123, 250-555-0142, (604) 555 0199 or 07700 900123. '
    + 'See https://example.org/people?id=7, www.example.net and sfu.ca/about.';
  const found = find(read(text)), of = (kind) => found.filter((f) => f.kind === kind).map((f) => f.text);
  assert.deepEqual(of('email'), ['anna.smith+work@uni.example.ac.uk', 'sam@example.com']);
  assert.deepEqual(of('phone'), ['+1 (604) 555-0123', '250-555-0142', '(604) 555 0199', '07700 900123']);
  assert.deepEqual(of('link'), ['https://example.org/people?id=7', 'www.example.net', 'sfu.ca/about']);
  assert.ok(found.filter((f) => f.kind !== 'person').every((f) => f.on && f.count === 1));
  // nothing inside an address is offered again as a name
  assert.deepEqual(found.filter((f) => !['email', 'phone', 'link'].includes(f.kind)), []);
  const rows = label(found.map((f) => ({ ...f, as: '' })));
  assert.equal(hide(read(text), rows).text, 'Write to Email 1 or <Email 2>. Call Phone 1, Phone 2, Phone 3 or Phone 4. See Link 1, Link 2 and Link 3.');
});

test('two numbers side by side are two numbers', () => {
  assert.deepEqual(find(read('Try 250-555-0142 250-555-0199 today.')).map((f) => f.text), ['250-555-0142', '250-555-0199']);
});

test('dates, years, times, prices and missing spaces are not phone numbers or web addresses', () => {
  const text = 'On 2024-01-15 and 15.01.2024, from 2019-2020, at 10:30. It cost 1234567.89 or 1,200,000. About 2000 3000 people, pages 10 20 30 40. '
    + '1\n00:00:01,000 --> 00:00:04,500\nIt ended.So we left.it was e.g. fine, i.e. good. Version 10.15.7 of file.txt.';
  assert.deepEqual(find(read(text)).filter((f) => ['email', 'phone', 'link'].includes(f.kind)).map((f) => f.text), []);
});

test('a capital in the middle of a sentence is offered, the start of a sentence and ordinary words are not', () => {
  const got = offered('Yesterday I met Priya in Kelowna. Then Sam and I went to Northgate Hospital. However, it was Monday and I said, Oh no. English is hard, said Priya.');
  assert.deepEqual(Object.keys(got).sort(), ['Kelowna', 'Northgate Hospital', 'Priya', 'Sam']);
  assert.equal(got.Priya.count, 2);
  assert.equal(got.Priya.kind, 'person');
  assert.equal(got.Kelowna.kind, 'place');
  assert.equal(got['Northgate Hospital'].kind, 'org');
  assert.ok(Object.values(got).every((f) => !f.on), 'a capital alone is a guess, so it is not ticked');
});

test('a name after a title, after "my name is", and a speaker label seen twice are ticked', () => {
  const got = offered('Interviewer: Who are you?\nAnna: My name is Anna Kowalski. I work with Dr. Patel and Mrs Lee.\nInterviewer: And?\nAnna: Her name\u2019s Priya. Call me Annie.\n'
    + 'Speaker 2: Hello.\nNote: this is a test.\nQ: Why?\nDR JONES: Because.\nDR JONES: Yes.');
  assert.deepEqual(Object.keys(got).filter((k) => got[k].on).sort(), ['Anna', 'Anna Kowalski', 'Annie', 'JONES', 'Lee', 'Patel', 'Priya']);
  assert.equal(got.Anna.why, 'label');
  assert.equal(got.Patel.why, 'title');
  assert.equal(got['Anna Kowalski'].why, 'intro');
  for (const role of ['Interviewer', 'Speaker', 'Note', 'Q', 'DR']) assert.ok(!(role in got), role);
});

test('the halves of a full name share its stand-in', () => {
  const text = 'My name is Anna Kowalski. People call Kowalski the boss. Anna likes that. Bob Kowalski is no relation, said Anna.';
  const rows = label(find(read(text)).map((f) => ({ ...f, as: '' })));
  const as = Object.fromEntries(rows.map((r) => [r.text, r.as]));
  assert.equal(as['Anna Kowalski'], 'Person 1');
  assert.equal(as.Anna, 'Person 1');
  assert.ok(rows.find((r) => r.text === 'Anna').on);
});

test('new stand-ins skip numbers already used, by a row or by the text', () => {
  const doc = read('Person 1 said that Anna and Sam met PERSON 3 in Leeds.');
  assert.deepEqual([...taken(doc)].sort(), ['person 1', 'person 3']);
  const rows = label([{ kind: 'person', on: true, as: '' }, { kind: 'person', on: true, as: 'Person 4' }, { kind: 'person', on: true, as: '' }, { kind: 'place', on: true, as: '' }, { kind: 'person', on: false, as: '' }], taken(doc));
  assert.deepEqual(rows.map((r) => r.as), ['Person 2', 'Person 4', 'Person 5', 'Place 1', '']);
});

test('the key says what was swapped, how often, and nothing else', () => {
  const text = 'Anna and Sam met Anna\u2019s boss at anna@example.com. SAM left.';
  const names = [{ text: 'Anna', as: 'Person 1' }, { text: 'Sam', as: 'Person 2' }, { text: 'Priya', as: 'Person 3' }, { text: 'anna@example.com', as: 'Email 1' }];
  const { text: out, parts, key } = hide(read(text), names);
  assert.equal(out, 'Person 1 and Person 2 met Person 1\u2019s boss at Email 1. Person 2 left.');
  assert.deepEqual(key, [{ as: 'Person 1', was: 'Anna', places: 2 }, { as: 'Person 2', was: 'Sam', places: 2 }, { as: 'Email 1', was: 'anna@example.com', places: 1 }]);
  // every stand-in in the text is in the key, as many times as the key says
  const put = parts.filter((_, i) => i % 2);
  assert.equal(put.length, key.reduce((n, k) => n + k.places, 0));
  for (const k of key) assert.equal(put.filter((p) => p === k.as).length, k.places);
  assert.equal(parts.join(''), out);
  // and the key puts the names back
  const back = parts.map((p, i) => (i % 2 ? key.find((k) => k.as === p).was : p)).join('');
  assert.equal(back.toLowerCase(), 'Anna and Sam met Anna\u2019s boss at anna@example.com. SAM left.'.toLowerCase());
  assert.equal(keyText(key), 'Email 1 = anna@example.com (1 place)\nPerson 1 = Anna (2 places)\nPerson 2 = Sam (2 places)');
});

test('an empty transcript, and one with nothing to hide', () => {
  for (const text of ['', '   \n\n ', 'nothing here but small words.']) {
    const doc = read(text);
    assert.deepEqual(find(doc), []);
    assert.deepEqual(hide(doc, [{ text: 'Anna', as: 'Person 1' }, { text: '', as: 'x' }, { text: '...', as: 'y' }]), { text, parts: [text], key: [] });
    assert.equal(keyText([]), '');
  }
});

test('100,000 words are read, searched and changed in well under a second or two', () => {
  const people = ['Anna Kowalski', 'Sam', 'Priya', 'Dr. Patel', 'Jean-Luc'];
  const line = (i) => `Interviewer: And then what happened with ${people[i % 5]} in Kelowna that year, do you remember it well?\nAnna: Well, ${people[(i + 2) % 5]} called me on 250-555-01${String(i % 100).padStart(2, '0')} and said the report was late again.\n`;
  let text = '';
  for (let i = 0; text.length < 620000; i++) text += line(i);
  const words = text.split(/\s+/).length;
  assert.ok(words >= 100000, `${words} words`);
  const began = performance.now();
  const doc = read(text), found = find(doc), rows = label(found.map((f) => ({ ...f, on: true, as: '' })), taken(doc)), out = hide(doc, rows);
  const took = performance.now() - began;
  assert.ok(took < 3000, `took ${Math.round(took)} ms`);
  assert.ok(!/Kowalski|Priya|Patel|Jean|Kelowna|555/.test(out.text));
  assert.ok(out.key.length >= 100);
  console.log(`      ${words} words, ${found.length} things found, ${out.parts.length >> 1} places changed, ${Math.round(took)} ms`);
});

test('text made to be slow is not slow', () => {
  const nasty = {
    'one endless word': 'a'.repeat(600000),
    'at signs': 'a@'.repeat(300000),
    'dots': 'a.'.repeat(300000),
    'almost emails': `${'a'.repeat(1500)}@${'b'.repeat(400)} `.repeat(300),
    'digits': '1'.repeat(600000),
    'digit groups': '12 34-56.78 (9) '.repeat(40000),
    'brackets': '(('.repeat(300000),
    'capitals': 'Aa Bb-Cc O\'Dd '.repeat(45000),
    'labels': 'Aa Bb Cc Dd Ee:\n'.repeat(40000),
    'lines': '\n'.repeat(600000),
    'every word a name': Array.from({ length: 60000 }, (_, i) => `the Zq${i.toString(36)}`).join(' '),
  };
  let slowest = 0;
  for (const [what, text] of Object.entries(nasty)) {
    const began = performance.now();
    const doc = read(text), found = find(doc);
    hide(doc, label(found.map((f) => ({ ...f, on: true, as: '' }))));
    const took = performance.now() - began;
    assert.ok(took < 3000, `${what}: ${Math.round(took)} ms`);
    slowest = Math.max(slowest, took);
  }
  console.log(`      slowest: ${Math.round(slowest)} ms`);
});

test('the page never writes pasted text as HTML', () => {
  const page = readFileSync(new URL('../docs/hide-names.js', import.meta.url), 'utf8');
  assert.ok(!/innerHTML|outerHTML|insertAdjacentHTML|document\.write|\beval\(|new Function/.test(page));
  // and it has no way to send anything
  for (const file of ['hide-names.js', 'names.js']) {
    assert.ok(!/\bfetch\(|XMLHttpRequest|sendBeacon|WebSocket|EventSource|localStorage|sessionStorage|indexedDB|document\.cookie/.test(readFileSync(new URL(`../docs/${file}`, import.meta.url), 'utf8')), file);
  }
});
