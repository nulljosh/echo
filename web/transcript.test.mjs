import test from 'node:test';
import assert from 'node:assert/strict';
import { RATE, pieces, lines, stuck, cues, srt, vtt, txt, stamp } from '../docs/transcript.js';

const tone = (seconds) => Float32Array.from({ length: seconds * RATE }, (_, i) => 0.3 * Math.sin(i / 5));

test('a short recording is one piece, a silent one is none', () => {
  assert.deepEqual(pieces(tone(10)), [[0, 10 * RATE]]);
  assert.deepEqual(pieces(new Float32Array(60 * RATE)), []);
});

test('a long recording is cut in the pause, not through a word', () => {
  const s = tone(60);
  s.fill(0, 24 * RATE, 25 * RATE);
  const cut = pieces(s);
  assert.ok(cut[0][1] >= 24 * RATE && cut[0][1] <= 25 * RATE, `cut at ${cut[0][1] / RATE}s`);
  for (let i = 1; i < cut.length; i++) assert.equal(cut[i][0], cut[i - 1][1]);
  assert.equal(cut.at(-1)[1], s.length);
  assert.ok(cut.every(([a, b]) => b - a <= 28 * RATE));
});

test('times move to where the piece sits, and an open end stops with the piece', () => {
  assert.deepEqual(lines([{ timestamp: [1, 3], text: ' Hi. ' }, { timestamp: [3, null], text: ' Bye.' }, { timestamp: [5, 6], text: ' ' }], 100, 20),
    [{ start: 101, end: 103, text: 'Hi.' }, { start: 103, end: 120, text: 'Bye.' }]);
});

test('a phrase written over and over is stuck, a speech that repeats itself is not', () => {
  assert.ok(stuck("Je l'ai dit, je l'ai dit, je l'ai dit, je l'ai dit, je l'ai dit"));
  assert.ok(stuck('Well. Thank you. Thank you. Thank you. Thank you.'));
  assert.ok(!stuck('No, no, no, no. Not today.'));
  assert.ok(!stuck('Ask not what your country can do for you, ask what you can do for your country. '.repeat(6)));
  assert.ok(!stuck(''));
});

const long = { start: 0, end: 12, text: 'And so, my fellow Americans, ask not what your country can do for you, ask what you can do for your country, and then ask once more.' };

test('subtitles keep to two rows of 42 characters and lose no words', () => {
  const c = cues([long]);
  assert.ok(c.length > 1);
  for (const { text } of c) { assert.ok(text.split('\n').length <= 2); for (const r of text.split('\n')) assert.ok(r.length <= 42, r); }
  assert.equal(c.map((x) => x.text).join(' ').replaceAll('\n', ' '), long.text);
  assert.equal(c[0].start, 0);
  assert.ok(Math.abs(c.at(-1).end - 12) < 1e-9);
  for (let i = 1; i < c.length; i++) assert.equal(c[i].start, c[i - 1].end);
  assert.ok(cues([{ start: 0, end: 4, text: '字'.repeat(100) }]).every((x) => x.text.split('\n').every((r) => r.length <= 42)));
});

test('files are written the way players read them', () => {
  assert.equal(stamp(3725.0456), '01:02:05,046');
  assert.equal(srt([{ start: 1, end: 2.5, text: 'Hi.' }, { start: 3, end: 4, text: 'Bye.' }]),
    '1\n00:00:01,000 --> 00:00:02,500\nHi.\n\n2\n00:00:03,000 --> 00:00:04,000\nBye.\n');
  assert.equal(vtt([{ start: 1, end: 2.5, text: 'Hi.' }]), 'WEBVTT\n\n00:00:01.000 --> 00:00:02.500\nHi.\n');
  assert.equal(txt([{ start: 0, end: 1, text: 'One.' }, { start: 1.2, end: 2, text: 'Two.' }, { start: 9, end: 10, text: 'Three.' }]), 'One. Two.\n\nThree.');
});
