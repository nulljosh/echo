// Hero scene. Echo's live view under the title hears a take and writes it word by word, the word being heard in blue as
// the app does it, the wave moving and the clock running; when the take ends, the export formats light in turn.
// Reduced motion gets a still scene.
(function () {
  var board = document.getElementById('board');
  if (!board) return;
  var still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  var el = function (t, c, x) { var e = document.createElement(t); if (c) e.className = c; if (x != null) e.textContent = x; return e; };
  var wait = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };

  // [kind, [speaker, line]...]
  var TAKES = [
    ['Meeting', [['You', 'Can we move the launch to Thursday?'], ['Them', 'Thursday works. I will tell the team tonight.']]],
    ['Memo', [['', 'Pick up milk, call the dentist, and send Sam the photos from Saturday.']]],
    ['French', [['', 'Bonjour, je voudrais un café et un croissant, s’il vous plaît.']]],
    ['Hot key', [['', 'Thanks, that works for me. Send it over when you are ready.']]],
    ['Lecture', [['', 'Photosynthesis turns light, water and carbon dioxide into sugar and oxygen.']]],
    ['Meeting', [['Them', 'What did the numbers look like last week?'], ['You', 'Up nine percent, mostly from the new signups.']]],
    ['File', [['', 'Interview, part two. She started the bakery in 1998 with one oven.']]],
    ['Spanish', [['', 'Hola, ¿a qué hora sale el próximo tren a Madrid?']]]
  ];
  var FMTS = ['.txt', '.md', '.srt', '.docx'];

  var bars = [], fmts = [];
  var take = board.appendChild(el('div', 'take'));
  var bar = take.appendChild(el('div', 'take-bar'));
  bar.appendChild(el('i'));
  var kind = bar.appendChild(el('span')), clock = bar.appendChild(el('time', '', '0:00'));
  var f = bar.appendChild(el('span', 'fmts'));
  FMTS.forEach(function (x) { fmts.push(f.appendChild(el('span', '', x))); });
  var wave = take.appendChild(el('div', 'wave'));
  for (var b = 0; b < 40; b++) bars.push(wave.appendChild(el('b')));
  var words = take.appendChild(el('p', 'words'));

  var onscreen = true;
  if ('IntersectionObserver' in window) new IntersectionObserver(function (es) { onscreen = es[0].isIntersecting; }).observe(board);
  var awake = function () { return (document.hidden || !onscreen) ? wait(400).then(awake) : Promise.resolve(); };
  function lit(n) { fmts.forEach(function (s, i) { s.className = i < n ? 'done' : i === n ? 'on' : ''; }); }
  function level(on) { bars.forEach(function (x) { x.style.height = on ? (12 + Math.random() * 88) + '%' : ''; }); }

  function play(t) {
    var seq = [], last = null;
    t[1].forEach(function (turn, ti) { seq.push({ who: turn[0], br: ti > 0 }); turn[1].split(' ').forEach(function (w) { seq.push({ w: w }); }); });
    kind.textContent = t[0]; clock.textContent = '0:00'; words.textContent = ''; lit(-1);
    function add(x) {
      if (x.who !== undefined) {
        if (x.br) words.appendChild(el('br'));
        if (x.who) words.appendChild(el('em', '', x.who));
        return;
      }
      if (last) last.className = '';
      last = words.appendChild(el('span', 'now', x.w)); words.appendChild(document.createTextNode(' '));
    }
    if (still) { seq.forEach(add); if (last) last.className = ''; lit(FMTS.length); return Promise.resolve(); }
    take.classList.add('rec');
    var t0 = Date.now(), q = wait(500);
    seq.forEach(function (x) {
      q = q.then(awake).then(function () {
        add(x); level(true);
        var s = Math.floor((Date.now() - t0) / 1000); clock.textContent = Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
        return wait(x.w ? 150 + Math.random() * 190 : 260);
      });
    });
    return q.then(function () {
      take.classList.remove('rec'); level(false); if (last) last.className = '';
      return FMTS.reduce(function (p, x, i) { return p.then(function () { lit(i); return wait(260); }); }, Promise.resolve());
    }).then(function () { lit(FMTS.length); return wait(2600); });
  }
  if (still) play(TAKES[0]);
  else (function loop(i) { play(TAKES[i % TAKES.length]).then(function () { loop(i + 1); }); })(0);
})();
