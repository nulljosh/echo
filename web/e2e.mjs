// The guide pages and the web transcriber, in real Chrome, on Cloudflare's local server (so _headers and the 404 apply).
//   npx wrangler pages dev docs --port 8799 &  then  node web/e2e.mjs [--pages]
// The recordings are public domain: Kennedy in 1961, and a LibriVox reading of Les anciens canadiens.
// --pages skips the speech model, for a computer too small to run it. CI runs everything.
import { chromium } from 'playwright';
import { mkdirSync, readFileSync } from 'node:fs';
import { stuck } from '../docs/transcript.js';

const BASE = process.env.BASE ?? 'http://localhost:8799', SITE = 'https://echo.jaybulb.com';
const GUIDES = ['transcribe-audio', 'voice-memo-to-text', 'audio-to-srt', 'meeting-transcript-without-a-bot'];
const SHOTS = process.env.SHOTS ?? 'web/shots', fixture = (f) => new URL(`fixtures/${f}`, import.meta.url).pathname;
mkdirSync(SHOTS, { recursive: true });
let bad = 0;
const check = (ok, what) => { console.log(`${ok ? 'PASS' : 'FAIL'}  ${what}`); if (!ok) bad++; };

const browser = await chromium.launch({ channel: 'chrome' });

// Every page, on a phone and a desktop, light and dark
const sitemap = await (await fetch(`${BASE}/sitemap.xml`)).text(), titles = new Set(), about = new Set();
for (const [size, width, height, scheme] of [['phone', 390, 844, 'light'], ['desktop', 1280, 900, 'dark']]) {
  const ctx = await browser.newContext({ viewport: { width, height }, colorScheme: scheme, reducedMotion: 'reduce', hasTouch: size === 'phone', isMobile: size === 'phone' });
  const page = await ctx.newPage(), errors = [];
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  page.on('pageerror', (e) => errors.push(String(e)));
  for (const slug of ['', ...GUIDES, 'app']) {
    errors.length = 0;
    const res = await page.goto(`${BASE}/${slug}`, { waitUntil: 'networkidle' });
    const seen = await page.evaluate(() => ({
      h1: document.querySelectorAll('h1').length, wide: document.documentElement.scrollWidth - innerWidth,
      canonical: document.querySelector('link[rel=canonical]')?.href, title: document.title, desc: document.querySelector('meta[name=description]')?.content,
      broken: [...document.images].filter((i) => i.loading !== 'lazy' && !i.naturalWidth).length,
      small: [...document.querySelectorAll('.tool .btn, .tool select, .tool-tabs button')].filter((b) => b.offsetHeight && b.offsetHeight < 44).length,
    }));
    const url = `${SITE}/${slug}`;
    check(res.status() === 200 && seen.h1 === 1 && seen.wide <= 0 && seen.canonical === url && !seen.broken && !seen.small && !errors.length && sitemap.includes(`<loc>${url}</loc>`),
      `${size} /${slug} ${JSON.stringify(seen)} ${errors.join(' ')}`);
    titles.add(seen.title); about.add(seen.desc);
    if (GUIDES.includes(slug)) {
      const links = await page.$$eval('main a[href^="/"], header a[href^="/"], footer a[href^="/"]', (as) => [...new Set(as.map((a) => a.pathname))]);
      for (const l of links) { const r = await fetch(BASE + l, { redirect: 'manual' }); if (r.status !== 200) check(false, `/${slug} links to ${l}, which answers ${r.status}`); }
    }
    await page.evaluate(() => Promise.all([...document.images].map((i) => { i.loading = 'eager'; return i.decode().catch(() => {}); })));
    await page.screenshot({ path: `${SHOTS}/${slug || 'home'}-${size}.png`, fullPage: slug !== '' });
  }
  await ctx.close();
}
check(titles.size === 6 && about.size === 6, 'every page has its own title and description');
check((await fetch(`${BASE}/nothing-here`)).status === 404, 'a made-up address is a 404');

if (!process.argv.includes('--pages')) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 1000 }, acceptDownloads: true }), page = await ctx.newPage();
  const sent = [], errors = [];
  ctx.on('request', (r) => { if (r.method() !== 'GET' && r.method() !== 'HEAD') sent.push(`${r.method()} ${r.url()}`); });
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  const status = page.locator('.tool-status'), area = page.locator('.tool textarea');
  const finished = async () => {
    await page.waitForFunction(() => /^(Done|This browser|That file|The speech)/.test(document.querySelector('.tool-status').textContent), null, { timeout: 300000 });
    return [await status.textContent(), await area.inputValue()];
  };
  const add = async (f) => { await page.evaluate(() => { document.querySelector('.tool-status').textContent = ''; }); await page.setInputFiles('.tool input[type=file]', typeof f === 'string' ? fixture(f) : f); return finished(); };
  const KENNEDY = /ask not what your country can do for you/i;

  await page.goto(`${BASE}/transcribe-audio`);
  await page.selectOption('[name=model]', 'quick');
  await page.click('[data-do=sample]');
  let [said, text] = await finished();
  check(KENNEDY.test(text), `sample, quick model: ${said} | ${text} ${errors.join(' ')}`);
  await page.screenshot({ path: `${SHOTS}/done-text.png` });

  await ctx.setOffline(true); // what the page tells people to try
  [said, text] = await add('talk.mp4');
  check(KENNEDY.test(text), `Wi-Fi off, MP4 video: ${said} | ${text}`);
  [said, text] = await add('long.mp3');
  check((text.match(/what your country can do for you/gi) ?? []).length >= 5, `Wi-Fi off, 66 seconds of MP3 in several pieces: ${said} | ${text}`);
  [said, text] = await add('french.mp3');
  check(/weak in French/.test(said) && text && !stuck(text) && !/\bthe\b/i.test(text), `quick model knows French when it hears it, and says it is weak there: ${said} | ${text}`);
  check(/no sound/.test((await add('silent.mp3'))[0]), 'silence is called silence');
  check(/can’t open/.test((await add({ name: 'notes.mp3', mimeType: 'audio/mpeg', buffer: Buffer.from('not a sound') }))[0]), 'a broken file says so');
  await ctx.setOffline(false);

  await page.goto(`${BASE}/audio-to-srt`);
  [said, text] = await add('talk.mp4');
  check(/^1\n00:00:0\d,\d{3} --> 00:00:\d\d,\d{3}\n/.test(text) && /country/.test(text), `SRT, better model: ${said}\n${text}`);
  const [file] = await Promise.all([page.waitForEvent('download'), page.click('[data-do=save]')]);
  check(file.suggestedFilename() === 'talk.srt' && readFileSync(await file.path(), 'utf8') === text, `downloads ${file.suggestedFilename()}`);
  await page.click('[data-show=vtt]');
  check((await area.inputValue()).startsWith('WEBVTT\n\n00:'), 'VTT too');
  await page.screenshot({ path: `${SHOTS}/done-srt.png` });

  await page.click('[data-show=txt]');
  // It opens with a Scottish name, Cameron of Locheill, which even this one hears as English.
  [said, text] = await add('french.mp3');
  check((text.match(/\b(les?|une?|des|que|dans|et)\b/gi) ?? []).length >= 3 && !stuck(text) && !/weak/.test(said), `French, better model: ${said} | ${text}`);

  await page.goto(`${BASE}/app`);
  await page.click('[data-tab=upload]');
  await page.setInputFiles('#fileInput', fixture('talk.mp4'));
  await page.waitForSelector('#transcriptionArea', { state: 'visible', timeout: 300000 });
  text = await page.textContent('#transcriptionText');
  check(KENNEDY.test(text), `the web app writes down the file it was given: ${text}`);
  await page.screenshot({ path: `${SHOTS}/done-app.png` });
  check(!sent.length, `nothing was sent anywhere ${sent.join(' ')}`);
}
await browser.close();
console.log(bad ? `${bad} failed` : 'all passed');
process.exit(bad ? 1 : 0);
