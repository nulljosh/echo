// The parts of the web transcriber that are only arithmetic and text: where to cut the sound, and how to write the
// files. No browser needed, so web/transcript.test.mjs runs them in plain Node.
export const RATE = 16000; // samples a second, what the speech model hears

const loudness = (s, from, to) => {
  let sum = 0;
  for (let i = from; i < to; i++) sum += s[i] * s[i];
  return Math.sqrt(sum / Math.max(1, to - from));
};

/** Cut sound into pieces the model can hear in one go, each cut at the quietest moment of its last 8 seconds so no
 *  word is split. Silent pieces are left out: the model makes words up when it hears nothing. */
export function pieces(samples, max = 28) {
  const out = [], n = samples.length, step = RATE / 5;
  for (let from = 0; from < n;) {
    let to = Math.min(n, from + max * RATE);
    if (to < n) {
      let quiet = Infinity, cut = to;
      for (let i = to - 8 * RATE; i + step <= to; i += step) {
        const l = loudness(samples, i, i + step);
        if (l < quiet) { quiet = l; cut = i + step / 2; }
      }
      to = cut;
    }
    if (loudness(samples, from, to) > 0.001) out.push([from, to]);
    from = to;
  }
  return out;
}

/** What the model returned for one piece, with times moved to where the piece sits in the recording. */
export function lines(chunks, offset, length) {
  return chunks.map(({ timestamp: [a, b], text }) => {
    const start = Math.min(a ?? 0, length), end = Math.min(b ?? length, length);
    return { start: offset + start, end: offset + Math.max(start, end), text: text.trim() };
  }).filter((l) => l.text);
}

/** The model can get stuck and write one short phrase over and over. People rarely say eight words or fewer four times
 *  in a row, so that counts as stuck. A single word needs eight: "no, no, no, no" is something people do say. */
export function stuck(text) {
  const w = text.toLowerCase().split(/[^\p{L}\p{N}'’]+/u).filter(Boolean);
  for (let n = 1; n <= 8; n++) {
    for (let i = n, same = 0; i < w.length; i++) {
      same = w[i] === w[i - n] ? same + 1 : 0;
      if (same >= n * (n === 1 ? 7 : 3)) return true;
    }
  }
  return false;
}

/** Lines as subtitles: at most two rows of 42 characters on screen, a long line shared out by its length. */
export function cues(said, row = 42) {
  return said.flatMap(({ start, end, text }) => {
    const rows = [];
    // Chinese and Japanese have no spaces, so a word longer than a row is cut to fit.
    for (const w of text.split(/\s+/).flatMap((w) => w.match(new RegExp(`.{1,${row}}`, 'gu')) ?? [])) {
      const last = rows[rows.length - 1];
      if (last !== undefined && last.length + 1 + w.length <= row) rows[rows.length - 1] = `${last} ${w}`;
      else rows.push(w);
    }
    const shown = [];
    for (let i = 0; i < rows.length; i += 2) shown.push(rows.slice(i, i + 2).join('\n'));
    const all = shown.reduce((n, t) => n + t.length, 0), time = Math.max(end - start, 0.5);
    let at = start;
    return shown.map((t) => { const from = at; at += time * t.length / all; return { start: from, end: at, text: t }; });
  });
}

/** 00:01:02,345 (SRT uses a comma, WebVTT a full stop) */
export function stamp(seconds, point = ',') {
  const ms = Math.round(Math.max(0, seconds) * 1000), pad = (n, w = 2) => String(n).padStart(w, '0');
  return `${pad(Math.floor(ms / 3600000))}:${pad(Math.floor(ms / 60000) % 60)}:${pad(Math.floor(ms / 1000) % 60)}${point}${pad(ms % 1000, 3)}`;
}

export const srt = (said) => cues(said).map((c, i) => `${i + 1}\n${stamp(c.start)} --> ${stamp(c.end)}\n${c.text}\n`).join('\n');
export const vtt = (said) => 'WEBVTT\n\n' + cues(said).map((c) => `${stamp(c.start, '.')} --> ${stamp(c.end, '.')}\n${c.text}\n`).join('\n');

/** Plain text: a new paragraph after a pause of 1.5 seconds. */
export const txt = (said) => said.reduce((out, l, i) => out + (i === 0 ? '' : l.start - said[i - 1].end > 1.5 ? '\n\n' : ' ') + l.text, '');
