// The guide pages and the web transcriber, in real Chrome, on Cloudflare's local server (so _headers and the 404 apply).
//   npx wrangler pages dev docs --port 8799 &  then  node web/e2e.mjs [--pages]
// The recordings are public domain: Kennedy in 1961, and a LibriVox reading of Les anciens canadiens.
// --pages skips the speech model, for a computer too small to run it. CI runs everything.
// Hide Names has no model in it, so all of its checks run either way.
import { chromium } from 'playwright';
import { mkdirSync, readFileSync } from 'node:fs';
import { stuck } from '../docs/transcript.js';

const BASE = process.env.BASE ?? 'http://localhost:8799', SITE = 'https://echo.jaybulb.com';
const GUIDES = ['transcribe-audio', 'voice-memo-to-text', 'audio-to-srt', 'meeting-transcript-without-a-bot', 'interview-transcription', 'hide-names'];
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
      // every question and answer in the page's FAQ data has to be on the page, word for word
      unseen: [...document.querySelectorAll('head script[type="application/ld+json"]')].flatMap((j) => JSON.parse(j.textContent)['@graph'] ?? [])
        .filter((g) => g['@type'] === 'FAQPage').flatMap((g) => g.mainEntity).flatMap((q) => [q.name, q.acceptedAnswer.text])
        .filter((t) => !document.querySelector('main').textContent.replace(/\s+/g, ' ').includes(t)),
    }));
    const url = `${SITE}/${slug}`;
    check(res.status() === 200 && seen.h1 === 1 && seen.wide <= 0 && seen.canonical === url && !seen.broken && !seen.small && !seen.unseen.length && !errors.length && sitemap.includes(`<loc>${url}</loc>`),
      `${size} /${slug} ${JSON.stringify(seen)} ${errors.join(' ')}`);
    titles.add(seen.title); about.add(seen.desc);
    if (GUIDES.includes(slug)) {
      const links = await page.$$eval('main a[href^="/"], header a[href^="/"], footer a[href^="/"]', (as) => [...new Set(as.map((a) => a.pathname))]);
      for (const l of links) { const r = await fetch(BASE + l, { redirect: 'manual' }); if (r.status !== 200) check(false, `/${slug} links to ${l}, which answers ${r.status}`); }
      const others = GUIDES.filter((g) => g !== slug && !links.includes(`/${g}`));
      if (others.length) check(false, `/${slug} has no link to ${others.join(', ')}`);
    }
    await page.evaluate(() => Promise.all([...document.images].map((i) => { i.loading = 'eager'; return i.decode().catch(() => {}); })));
    await page.screenshot({ path: `${SHOTS}/${slug || 'home'}-${size}.png`, fullPage: slug !== '' });
  }
  await ctx.close();
}
check(titles.size === GUIDES.length + 2 && about.size === GUIDES.length + 2, 'every page has its own title and description');
check((await fetch(`${BASE}/nothing-here`)).status === 404, 'a made-up address is a 404');

// Hide Names, on a phone, with the network cut once the page has loaded. Nothing in it needs a speech model.
{
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, acceptDownloads: true, permissions: ['clipboard-read', 'clipboard-write'] });
  const page = await ctx.newPage(), errors = [], asked = [];
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto(`${BASE}/hide-names`, { waitUntil: 'networkidle' });
  ctx.on('request', (r) => { if (!/^(blob|data):/.test(r.url())) asked.push(`${r.method()} ${r.url()}`); });
  await ctx.setOffline(true);
  const view = page.locator('.names-view'), row = (name) => page.locator('.names-row').filter({ has: page.locator('.names-text', { hasText: new RegExp(`^${name}$`) }) });
  const ticked = () => page.$$eval('.names-row.on .names-text', (all) => all.map((n) => n.textContent));
  const saved = async () => { const [file] = await Promise.all([page.waitForEvent('download'), page.click('[data-do=save]')]); return [file.suggestedFilename(), readFileSync(await file.path(), 'utf8')]; };
  const settled = () => page.waitForTimeout(400); // typing a stand-in waits a moment before the preview follows

  await page.click('[data-do=sample]');
  let text = await view.textContent();
  check(JSON.stringify(await ticked()) === JSON.stringify(['anna.kowalski@example.com', '250-555-0142', 'northgate.example.org/maternity', 'Anna', 'Anna Kowalski', 'Patel'])
    && text.includes('Person 1: Sure. My name is Person 1 and') && text.includes('Dr. Person 2') && text.includes('Email 1, or call Phone 1') && text.includes('Person 1\'s first year') && !/Kowalski|Patel|@|555/.test(text),
    `sample: shapes and sure names are ticked and swapped: ${await ticked()} | ${text}`);
  check(/Priya/.test(text) && /Sam,/.test(text) && /Kelowna/.test(text), 'a name it missed and names it only guessed at are still there, for the person to deal with');

  await page.fill('.names-add input', 'Priya');
  await page.click('.names-add button');
  await row('Sam').locator('[data-do=pick]').check();
  await row('Kelowna').locator('[data-do=pick]').check();
  await row('Northgate Hospital').locator('[data-do=pick]').check();
  await row('Anna').locator('[data-do=as]').fill('Midwife A');
  await settled();
  text = await view.textContent();
  check(text.includes('Midwife A: Sure. My name is Midwife A and I\'m a midwife at Organization 1 in Place 1.') && !/Anna|Priya|Sam\b|Kelowna|Northgate/.test(text),
    `added, ticked and renamed, and the full name follows its first name: ${text}`);
  const marks = await view.locator('mark').allTextContents();
  check(marks.length === 13 && (await page.locator('.tool-status').textContent()) === 'Changed 13 places, using 9 stand-ins.', `the count is the number of swaps shown: ${marks.length}`);

  const [file, body] = await saved();
  check(file === 'sample-names-hidden.txt' && body === `${text}\n`, `downloads ${file}, the same words as the preview`);
  await page.click('[data-do=copy]');
  check((await page.evaluate(() => navigator.clipboard.readText())) === text, 'copies the same words');
  await page.click('[data-show=key]');
  const key = await view.textContent(), [keyFile, keyBody] = await saved();
  const lines = key.split('\n').map((l) => /^(.+) = (.+) \((\d+) places?\)$/.exec(l));
  check(keyFile === 'sample-key.txt' && keyBody === `${key}\n` && lines.length === 10 && lines.every(Boolean) && key.includes('Midwife A = Anna Kowalski (1 place)') && key.includes('Midwife A = Anna (4 places)')
    && lines.reduce((n, l) => n + Number(l[3]), 0) === marks.length && lines.every((l) => marks.filter((m) => m === l[1]).length >= Number(l[3]) && !body.includes(l[2])) && !body.includes(' = '),
    `the key is its own file and accounts for every swap: ${key}`);
  await page.screenshot({ path: `${SHOTS}/names-key-phone.png` });
  await page.click('[data-show=text]');
  const sizes = await page.evaluate(() => ({
    wide: document.documentElement.scrollWidth - innerWidth,
    small: [...document.querySelectorAll('.tool .btn, .tool select, .tool-tabs button, .tool input[type=text], .names-all button, .names-pick, .names-drop')].filter((b) => b.offsetHeight && b.offsetHeight < 44).map((b) => b.className || b.dataset.do),
  }));
  check(sizes.wide <= 0 && !sizes.small.length, `in use on a phone: nothing runs off the side, everything is big enough to tap ${JSON.stringify(sizes)}`);
  await page.screenshot({ path: `${SHOTS}/names-in-use-phone.png`, fullPage: true });

  // "will" the word and Will the person
  await page.fill('#names-text', 'I will ask Will. Will will know, I said to Dr. Brown, and the brown dog agreed.');
  await page.fill('.names-add input', 'Will');
  await page.click('.names-add button');
  await settled();
  text = await view.textContent();
  check(text === 'I will ask Person 2. Person 2 will know, I said to Dr. Person 1, and the Person 1 dog agreed.' && (await row('Will').locator('.names-caps').textContent()).includes('2 places'), `an ordinary word added as a name keeps its lower-case uses: ${text}`);
  await row('Brown').locator('[data-do=caps]').check();
  check((await view.textContent()).endsWith('Dr. Person 1, and the brown dog agreed.'), 'and any other name can be told to do the same');

  // A text file opens in the box and gives the download its name. Anything else is turned away, and the text stays.
  await page.click('[data-do=clear]');
  await page.setInputFiles('.tool input[type=file]', { name: 'interview 3.txt', mimeType: 'text/plain', buffer: Buffer.from('Anna: Hello.\nAnna: My name is Anna Kowalski.') });
  await page.waitForFunction(() => document.querySelector('#names-text').value.length > 0, null, { timeout: 30000 }).catch(() => {});
  const [opened] = await saved();
  await page.setInputFiles('.tool input[type=file]', { name: 'interview 3.docx', mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', buffer: Buffer.from('PK, not text') });
  await page.waitForFunction(() => /not a plain text file/.test(document.querySelector('[data-say=in]').textContent), null, { timeout: 30000 }).catch(() => {});
  check(opened === 'interview 3-names-hidden.txt' && (await view.textContent()) === 'Person 1: Hello.\nPerson 1: My name is Person 1.' && (await page.inputValue('#names-text')) === 'Anna: Hello.\nAnna: My name is Anna Kowalski.',
    `a text file opens and names the download, and a Word file is turned away with the text left alone: ${opened} | ${await view.textContent()} | ${await page.textContent('[data-say=in]')}`);

  // Pasted markup is only ever text: in the box, in the list, as a stand-in, in the preview and in the key
  await page.click('[data-do=clear]');
  await page.fill('#names-text', '<img src=x onerror="window.pwned=1"> My name is <b>Bold</b> Smith. Dr. <script>window.pwned=2</script> said <a href="javascript:window.pwned=3">hi</a> to Bold.');
  await page.fill('.names-add input', '<script>window.pwned=2</script>, <img src=x onerror=window.pwned=4>');
  await page.click('.names-add button');
  await row('Bold').locator('[data-do=pick]').check();
  await row('Bold').locator('[data-do=as]').fill('<i onmouseover=window.pwned=5>x</i>');
  await page.click('[data-show=key]');
  const keyShown = await view.textContent();
  await page.click('[data-show=text]');
  const safe = await page.evaluate(() => ({
    pwned: window.pwned ?? null, made: document.querySelectorAll('.names-view :not(mark), .names-list :is(img, svg, script, b, i, a)').length,
    text: document.querySelector('.names-view').textContent, list: document.querySelector('.names-list').textContent,
  }));
  check(safe.pwned === null && safe.made === 0 && safe.text.startsWith('<img src=x onerror="window.pwned=1"> My name is <b><i onmouseover=window.pwned=5>x</i></b> Smith. Dr. Person 1 said')
    && safe.list.includes('<img src=x onerror=window.pwned=4>') && keyShown.includes('<i onmouseover=window.pwned=5>x</i> = Bold (2 places)') && keyShown.includes('Person 1 = <script>window.pwned=2</script> (1 place)'),
    `pasted markup stays text: ${JSON.stringify(safe)} ${keyShown}`);

  // 100,000 words: the list and the first part of the preview arrive quickly, and the tab keeps answering
  await page.click('[data-do=clear]');
  const big = await page.evaluate(async () => {
    const people = ['Anna Kowalski', 'Sam', 'Priya', 'Dr. Patel', 'Jean-Luc'];
    let text = '';
    for (let i = 0; text.length < 620000; i++) text += `Interviewer: And then what happened with ${people[i % 5]} in Kelowna that year, do you remember it well?\nAnna: Well, ${people[(i + 2) % 5]} called me on 250-555-01${String(i % 100).padStart(2, '0')} and said the report was late again.\n`;
    const box = document.querySelector('#names-text'), status = document.querySelector('.tool-status'), view = document.querySelector('.names-view');
    let longest = 0;
    new PerformanceObserver((l) => { for (const e of l.getEntries()) longest = Math.max(longest, e.duration); }).observe({ entryTypes: ['longtask'] });
    const until = (ok) => new Promise((done) => { const look = () => (ok() ? done() : setTimeout(look, 10)); look(); });
    let began = performance.now();
    box.value = text; box.dispatchEvent(new Event('input', { bubbles: true }));
    await until(() => status.textContent.startsWith('Changed'));
    const first = performance.now() - began;
    // type a stand-in, one letter at a time
    const as = document.querySelector('.names-row.on [data-do=as]');
    began = performance.now();
    for (const letter of 'Nurse') { as.value += letter; as.dispatchEvent(new Event('input', { bubbles: true })); await new Promise((r) => setTimeout(r, 30)); }
    const typing = performance.now() - began;
    await until(() => [...view.querySelectorAll('mark')].some((m) => m.textContent.endsWith('Nurse')));
    const shown = view.textContent.length;
    view.scrollTop = view.scrollHeight;
    await until(() => view.textContent.length > shown);
    await new Promise((r) => setTimeout(r, 100));
    return { words: text.split(/\s+/).length, first: Math.round(first), typing: Math.round(typing), longest: Math.round(longest), shown, more: view.textContent.length, rows: document.querySelectorAll('.names-row').length, places: status.textContent };
  });
  const [, whole] = await saved();
  check(big.words >= 100000 && big.first < 6000 && big.typing < 2000 && big.longest < 4000 && big.shown <= 25000 && big.more > big.shown && big.more < 70000 && whole.length > 500000 && !/Kowalski|Patel|555/.test(whole),
    `100,000 words: ${JSON.stringify(big)}, and the download has all ${whole.length} characters`);

  check(!asked.length && !errors.length, `with the network cut, the page asked for nothing and nothing failed ${asked.join(' ')} ${errors.join(' ')}`);
  await ctx.close();
}

// The interview page: the paragraph for an ethics form copies whole, and a finished transcript crosses to Hide Names.
// The transcript here is put in by hand, so this runs without the speech model. The real thing is checked further down.
{
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 900 }, permissions: ['clipboard-read', 'clipboard-write'] });
  const page = await ctx.newPage();
  await page.goto(`${BASE}/interview-transcription`, { waitUntil: 'networkidle' });
  await page.click('[data-copy=ethics]');
  const copied = await page.evaluate(() => navigator.clipboard.readText()), worker = readFileSync(new URL('../docs/transcribe-worker.js', import.meta.url), 'utf8');
  check(copied === (await page.textContent('#ethics')).trim() && /jsDelivr/.test(copied) && /Hugging Face/.test(copied) && /cdn\.jsdelivr\.net/.test(worker) && !/remoteHost/.test(worker),
    `the ethics paragraph copies whole, and names the two places the code downloads from: ${copied.slice(0, 80)}`);
  await page.evaluate(() => { const t = document.querySelector('.tool'); t.querySelector('.tool-out').hidden = false; t.querySelector('textarea').value = 'My name is Anna Kowalski. I work with Dr. Patel.'; });
  const [names] = await Promise.all([ctx.waitForEvent('page'), page.click('.tool-out a[href="/hide-names"]')]);
  await names.waitForFunction(() => document.querySelector('.names-view')?.textContent.includes('Person'), null, { timeout: 30000 }).catch(() => {});
  check((await names.inputValue('#names-text')) === 'My name is Anna Kowalski. I work with Dr. Patel.' && (await names.textContent('.names-view')) === 'My name is Person 1. I work with Dr. Person 2.' && /other tab/.test(await names.textContent('[data-say=in]')),
    `Hide names opens the other page with the transcript in it: ${await names.textContent('.names-view')}`);
  await names.reload({ waitUntil: 'networkidle' });
  await names.waitForFunction(() => document.querySelector('#names-text').value.length > 0, null, { timeout: 30000 }).catch(() => {});
  check((await names.inputValue('#names-text')).startsWith('My name is Anna'), 'and it comes across again if that tab is reloaded');
  await ctx.close();
  // opened on its own, the page has nobody to ask and stays empty
  const alone = await browser.newPage();
  await alone.goto(`${BASE}/hide-names`, { waitUntil: 'networkidle' });
  check((await alone.inputValue('#names-text')) === '' && !(await alone.isVisible('.names-view')), 'opened on its own, Hide Names starts empty');
  await alone.close();
}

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

  await page.goto(`${BASE}/interview-transcription`);
  await page.selectOption('[name=model]', 'quick');
  [said, text] = await add('talk.mp4');
  const [names] = await Promise.all([ctx.waitForEvent('page'), page.click('.tool-out a[href="/hide-names"]')]);
  await names.waitForFunction(() => document.querySelector('#names-text').value.length > 0, null, { timeout: 30000 }).catch(() => {});
  check(KENNEDY.test(text) && (await names.inputValue('#names-text')) === text, `the interview page writes it down and passes it to Hide Names: ${said} | ${text}`);
  await names.close();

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
