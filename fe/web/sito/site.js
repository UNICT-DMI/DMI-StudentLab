(function () {
  // Schede che compaiono entrando nello schermo.
  var cards = document.querySelectorAll('.card');
  if (!('IntersectionObserver' in window)) { cards.forEach(function (c) { c.classList.add('in'); }); }
  else {
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } });
    }, { threshold: 0.15 });
    cards.forEach(function (c) { io.observe(c); });
  }

  // Scintille dorate.
  var box = document.querySelector('.sparks');
  if (box && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    for (var i = 0; i < 24; i++) {
      var s = document.createElement('i');
      s.style.left = (Math.random() * 100) + '%';
      s.style.top = (55 + Math.random() * 45) + '%';
      s.style.animationDelay = (-Math.random() * 7) + 's';
      s.style.animationDuration = (5 + Math.random() * 5) + 's';
      var k = 0.5 + Math.random();
      s.style.width = s.style.height = (4 * k) + 'px';
      box.appendChild(s);
    }
  }

  // Frecce delle schermate.
  var strip = document.querySelector('.strip');
  document.querySelectorAll('[data-scroll]').forEach(function (b) {
    b.addEventListener('click', function () {
      if (strip) strip.scrollBy({ left: Number(b.getAttribute('data-scroll')) * 260, behavior: 'smooth' });
    });
  });

  // Mostra solo le immagini del dispositivo da cui si apre la pagina.
  (function () {
    var ua = navigator.userAgent || '';
    var touchMac = (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    var device = 'pc';
    if (/iPhone|iPod/i.test(ua) || (/Android/i.test(ua) && /Mobile/i.test(ua))) device = 'tel';
    else if (/iPad|Tablet/i.test(ua) || /Android/i.test(ua) || touchMac) device = 'tab';
    else if (window.innerWidth < 600) device = 'tel';
    document.querySelectorAll('.panel[data-device]').forEach(function (p) {
      p.hidden = p.getAttribute('data-device') !== device;
    });
  })();

  // Presentazioni a dissolvenza: cambiano da sole ogni 4,5 s (solo il pannello visibile).
  var still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  document.querySelectorAll('.show').forEach(function (show) {
    var imgs = show.querySelectorAll('.frames img');
    var dots = show.querySelectorAll('.dots button');
    var i = 0;
    function go(n) {
      i = (n + imgs.length) % imgs.length;
      imgs.forEach(function (im, k) { im.classList.toggle('on', k === i); });
      dots.forEach(function (d, k) { d.classList.toggle('on', k === i); });
    }
    dots.forEach(function (d, k) { d.addEventListener('click', function () { go(k); }); });
    if (!still && imgs.length > 1) {
      setInterval(function () { if (show.offsetParent !== null && !document.hidden) go(i + 1); }, 4500);
    }
  });

  // Consenso cookie, come negli altri siti: Accetta tutti / Rifiuta / Personalizza.
  // La scelta resta in questo browser e si richiede dopo 6 mesi o se cambia la versione.
  // Gli script facoltativi (oggi nessuno) devono partire solo se window.studentlabConsent.allows('stats'|'ext').
  var KEY = 'studentlab.consenso', VERSION = 1, MAX_AGE = 1000 * 60 * 60 * 24 * 182;
  var banner = document.getElementById('consent'), prefs = document.getElementById('prefs');
  function read() {
    try { var c = JSON.parse(localStorage.getItem(KEY) || 'null');
      if (c && c.v === VERSION && Date.now() - c.at < MAX_AGE) return c; } catch (e) {}
    return null;
  }
  function save(stats, ext) {
    var c = { v: VERSION, at: Date.now(), necessary: true, stats: !!stats, ext: !!ext };
    try { localStorage.setItem(KEY, JSON.stringify(c)); } catch (e) {}
    if (banner) banner.hidden = true;
    if (prefs) prefs.hidden = true;
    document.dispatchEvent(new CustomEvent('studentlab:consent', { detail: c }));
    return c;
  }
  window.studentlabConsent = {
    get: read,
    allows: function (k) { var c = read(); return !!(c && c[k]); },
    open: function () {
      var c = read() || {};
      var s = document.getElementById('c-stats'), x = document.getElementById('c-ext');
      if (s) s.checked = !!c.stats; if (x) x.checked = !!c.ext;
      if (prefs) prefs.hidden = false;
    }
  };
  document.querySelectorAll('[data-consent]').forEach(function (b) {
    b.addEventListener('click', function () {
      var a = b.getAttribute('data-consent');
      if (a === 'accept') save(true, true);
      else if (a === 'reject') save(false, false);
      else if (a === 'custom') window.studentlabConsent.open();
      else if (a === 'save') save(document.getElementById('c-stats').checked, document.getElementById('c-ext').checked);
    });
  });
  document.querySelectorAll('[data-open-consent]').forEach(function (a) {
    a.addEventListener('click', function (ev) { ev.preventDefault(); window.studentlabConsent.open(); });
  });
  if (prefs) prefs.addEventListener('click', function (ev) { if (ev.target === prefs) prefs.hidden = true; });
  document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape' && prefs && !prefs.hidden) prefs.hidden = true; });
  if (location.hash === '#preferenze-cookie') window.studentlabConsent.open();
  else if (banner && !read()) banner.hidden = false;

  // Moduli «Contattaci» e «Segnala un contenuto»: arrivano per email a StudentLab.
  document.querySelectorAll('form[data-contact]').forEach(function (form) {
    var started = Date.now();
    var status = form.querySelector('.status');
    var btn = form.querySelector('button[type=submit]');
    var msg = form.querySelector('textarea');
    var count = form.querySelector('.count');
    if (msg && count) msg.addEventListener('input', function () { count.textContent = msg.value.length + ' / 4000'; });
    var params = new URLSearchParams(location.search);
    var preset = params.get('link');
    if (preset && form.elements.link) form.elements.link.value = preset.slice(0, 500);
    var topic = params.get('argomento');
    if (topic && form.elements.subject) {
      Array.prototype.forEach.call(form.elements.subject.options, function (o) {
        if (o.text.toLowerCase().indexOf(topic.toLowerCase()) === 0) form.elements.subject.value = o.value;
      });
    }
    form.addEventListener('submit', function (ev) {
      ev.preventDefault();
      if (!form.reportValidity()) return;
      var f = form.elements;
      var data = {
        kind: form.getAttribute('data-contact'),
        name: f.name.value, email: f.email.value,
        subject: f.subject ? f.subject.value : '', reason: f.reason ? f.reason.value : '',
        link: f.link ? f.link.value.trim() : '', message: f.message.value,
        consent: f.consent.checked, website: f.website.value, elapsed_ms: Date.now() - started
      };
      btn.disabled = true; status.className = 'status'; status.textContent = 'Invio in corso…';
      // Il server scarta come automatici gli invii fatti in meno di 3 secondi: chi compila
      // molto in fretta (o con il riempimento automatico) aspetta solo un attimo in più.
      var wait = Math.max(0, 3200 - (Date.now() - started));
      setTimeout(function () { send(data); }, wait);
    });
    function send(data) {
      data.elapsed_ms = Date.now() - started;
      fetch((window.STUDENTLAB_API || '') + '/site/contact', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data)
      }).then(function (r) {
        return r.json().catch(function () { return {}; }).then(function (j) { return { ok: r.ok, j: j }; });
      }).then(function (res) {
        if (res.ok) {
          form.reset(); if (count) count.textContent = '0 / 4000';
          status.className = 'status ok';
          status.textContent = data.kind === 'segnalazione'
            ? 'Grazie: la segnalazione è arrivata. La controlliamo e, se serve, ti scriviamo.'
            : 'Grazie: il messaggio è arrivato. Ti rispondiamo all’email che hai indicato.';
        } else {
          status.className = 'status err';
          status.textContent = (res.j && typeof res.j.detail === 'string') ? res.j.detail
            : 'Non siamo riusciti a inviare il messaggio. Riprova o scrivi a studentlabdmi@gmail.com.';
        }
      }).catch(function () {
        status.className = 'status err';
        status.textContent = 'Connessione non riuscita. Riprova o scrivi a studentlabdmi@gmail.com.';
      }).then(function () { btn.disabled = false; });
    }
  });

  // ===== Download: negozi ufficiali e file del sito, scelti per il dispositivo di chi guarda =====
  var cfg = window.STUDENTLAB_DOWNLOADS || {};
  var stores = cfg.stores || {};
  var builds = cfg.builds || {};
  var API = window.STUDENTLAB_API || '';
  var still = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function getJSON(url, ms) {
    return new Promise(function (resolve) {
      if (!window.fetch) { resolve(null); return; }
      var done = false;
      var timer = setTimeout(function () { done = true; resolve(null); }, ms || 4000);
      fetch(url, { cache: 'no-store' }).then(function (r) {
        var type = r.headers.get('content-type') || '';
        return r.ok && type.indexOf('json') !== -1 ? r.json() : null;
      }).then(function (j) {
        if (!done) { done = true; clearTimeout(timer); resolve(j && typeof j === 'object' ? j : null); }
      }).catch(function () { if (!done) { done = true; clearTimeout(timer); resolve(null); } });
    });
  }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; }
  function soon(label) { var s = el('span', 'soon wob', label || 'In arrivo'); return s; }

  // Badge Google Play: immagine ufficiale se c'è, altrimenti il badge di testo. Finché non c'è il link, «In arrivo» che dondola.
  function paintPlay(url) {
    document.querySelectorAll('.gp:not(.ios)').forEach(function (a) {
      if (url) { a.setAttribute('href', url); a.removeAttribute('aria-disabled'); a.setAttribute('rel', 'noopener'); }
      var old = a.querySelector('.soon'); if (old) old.remove();
      if (cfg.playBadge && !a.classList.contains('has-img')) {
        var img = new Image();
        img.onload = function () {
          img.alt = 'Disponibile su Google Play';
          a.textContent = ''; a.appendChild(img); a.classList.add('has-img');
          if (!a.getAttribute('href')) a.appendChild(soon());
        };
        img.src = cfg.playBadge;
      }
      if (!url) a.appendChild(soon());
    });
  }
  paintPlay(stores.android && stores.android.url);

  // «Versione web»: su Android, se StudentLab è installata si apre l'app (intent con il nome del pacchetto),
  // altrimenti Chrome apre la versione web. Altrove porta alla versione web e basta.
  function webAppLink() {
    var web = location.origin + '/';
    var ua = navigator.userAgent || '';
    if (/android/i.test(ua) && !/CrOS/.test(ua)) {
      return 'intent://apri#Intent;scheme=studentlab;package=' + (cfg.packageId || 'net.studentlab.app') +
        ';S.browser_fallback_url=' + encodeURIComponent(web) + ';end';
    }
    return web;
  }
  // Rete di sicurezza per i browser Android che non capiscono intent:// (o ignorano l'indirizzo di riserva):
  // se dopo 1,5 secondi la pagina è ancora davanti (l'app non si è aperta), si va alla versione web.
  function openWebApp(ev) {
    var link = webAppLink();
    if (link.indexOf('intent:') !== 0) return;   // non Android: il link normale va bene
    if (ev) ev.preventDefault();
    var gone = false;
    var mark = function () { if (document.hidden) gone = true; };
    document.addEventListener('visibilitychange', mark);
    setTimeout(function () {
      document.removeEventListener('visibilitychange', mark);
      if (!gone && !document.hidden) window.location.href = location.origin + '/';
    }, 1500);
    window.location.href = link;
  }
  document.querySelectorAll('a[data-webapp]').forEach(function (a) {
    a.setAttribute('href', webAppLink());
    a.addEventListener('click', openWebApp);
  });

  var rec = document.getElementById('rec');
  // Link dei negozi impostati dall'Admin Panel («Aggiornamenti dell'app»): valgono anche qui.
  var remote = getJSON(API + '/app_version', 3500).then(function (j) {
    if (!j) return null;
    if (/^https:\/\/play\.google\.com\//.test(j.android_url || '')) { stores.android = stores.android || {}; stores.android.url = j.android_url; }
    if (/^https:\/\/apps\.apple\.com\//.test(j.ios_url || '')) { stores.ios = stores.ios || {}; stores.ios.url = j.ios_url; }
    // windows_url, linux_url, macos_url dell'Admin Panel servono all'app (avviso di aggiornamento → questa pagina):
    // qui non si usano, i file arrivano dai .json qui sotto.
    if (stores.android && stores.android.url) paintPlay(stores.android.url);
    return j;
  });
  if (!rec) return;

  // --- 1. Che dispositivo è ---
  function detect() {
    var ua = navigator.userAgent || '';
    var uad = navigator.userAgentData;
    var p = (uad && uad.platform) || navigator.platform || '';
    var d = { os: null, ver: null, approx: false, arch: null, model: '', kind: '' };
    var m;
    if (/CrOS/.test(ua)) { d.os = 'android'; d.kind = 'Chromebook'; }
    else if (/android/i.test(ua)) {
      d.os = 'android'; d.kind = /Mobile/i.test(ua) ? 'Telefono' : 'Tablet';
      if ((m = ua.match(/Android\s([\d.]+)/i))) d.ver = parseFloat(m[1]);
      if ((m = ua.match(/Android [\d.]+;\s*(?:[a-z]{2}[-_][a-z]{2};\s*)?([^;)]+?)(?:\sBuild\/|\))/i)) && m[1] !== 'K') d.model = m[1].trim();
      if (!d.model && d.ver === 10) d.approx = true;   // Chrome nasconde modello e versione: «10» è finto
      if (/aarch64|arm64/i.test(ua)) d.arch = 'arm64'; else if (/armv7|armv8l/i.test(ua)) d.arch = 'arm'; else if (/x86_64/i.test(ua)) d.arch = 'x64';
    } else if (/iPhone|iPod/.test(ua)) {
      d.os = 'ios'; d.kind = 'iPhone';
      if ((m = ua.match(/OS (\d+)_(\d+)/))) d.ver = parseFloat(m[1] + '.' + m[2]);
    } else if (/iPad/.test(ua) || (p === 'MacIntel' && navigator.maxTouchPoints > 1)) {
      d.os = 'ios'; d.kind = 'iPad';
      if ((m = ua.match(/(?:OS (\d+)_(\d+))|(?:Version\/(\d+)\.(\d+))/))) d.ver = parseFloat((m[1] || m[3]) + '.' + (m[2] || m[4]));
    } else if (/Win/i.test(p) || /Windows/.test(ua)) {
      d.os = 'windows'; d.kind = 'Computer';
      if (/ARM64/i.test(ua)) d.arch = 'arm64'; else if (/Win64|WOW64|x64/i.test(ua)) d.arch = 'x64';
      if (/Windows NT 10/.test(ua)) { d.ver = 10; d.approx = true; }   // Windows 11 si presenta come 10
    } else if (/Mac/i.test(p) || /Mac OS X/.test(ua)) {
      d.os = 'macos'; d.kind = 'Mac';
    } else if (/Linux|X11/i.test(p + ' ' + ua)) {
      d.os = 'linux'; d.kind = 'Computer';
      if (/aarch64|arm64/i.test(ua + p)) d.arch = 'arm64'; else if (/x86_64|amd64/i.test(ua + p)) d.arch = 'x64';
    }
    if (!uad || !uad.getHighEntropyValues) return Promise.resolve(d);
    return uad.getHighEntropyValues(['model', 'platformVersion', 'architecture', 'bitness']).then(function (h) {
      var a = (h.architecture || '').toLowerCase(), b = h.bitness;
      var arch = a === 'arm' ? (b === '64' ? 'arm64' : 'arm') : a === 'x86' ? (b === '64' ? 'x64' : 'x86') : null;
      if (arch) d.arch = arch;
      var v = parseFloat(h.platformVersion || '');
      if (d.os === 'android') { if (h.model) d.model = h.model; if (v) { d.ver = v; d.approx = false; } }
      else if (d.os === 'windows') { var major = parseInt(h.platformVersion || '0', 10); if (major) { d.ver = major >= 13 ? 11 : 10; d.approx = false; } }
      else if (d.os === 'macos' && v) d.ver = v;
      return d;
    }).catch(function () { return d; });
  }

  var ARCH = { arm64: 'ARM a 64 bit', arm: 'ARM a 32 bit', x64: 'Intel/AMD a 64 bit', x86: 'Intel/AMD a 32 bit' };
  var OSN = { android: 'Android', ios: 'iOS', windows: 'Windows', macos: 'macOS', linux: 'Linux' };
  var PLAT = {
    android: { title: 'Android', what: 'telefono, tablet e Chromebook', store: 'android' },
    ios: { title: 'iPhone e iPad', what: 'iOS e iPadOS', store: 'ios' },
    windows: { title: 'Windows', what: 'Windows 10 e 11' },
    macos: { title: 'macOS', what: 'Mac con processore Intel o Apple' },
    linux: { title: 'Linux', what: 'Ubuntu e derivate' },
    web: { title: 'Web', what: 'dal browser, senza installare' }
  };
  // API di Android → versione di Android, per leggere il minimo richiesto dall'APK
  var SDK = { 21: 5, 22: 5.1, 23: 6, 24: 7, 25: 7.1, 26: 8, 27: 8.1, 28: 9, 29: 10, 30: 11, 31: 12, 32: 12.1, 33: 13, 34: 14, 35: 15, 36: 16 };
  function nice(v) { return String(v).replace('.', ','); }
  function deviceLabel(d) {
    if (!d.os) return 'Dispositivo non riconosciuto';
    var parts = [];
    if (d.os === 'android') {
      parts.push(d.model || (d.kind === 'Chromebook' ? 'Chromebook' : d.kind + ' Android'));
      if (d.kind !== 'Chromebook') parts.push(d.ver && !d.approx ? 'Android ' + nice(d.ver) : 'Android');
    } else if (d.os === 'ios') {
      parts.push(d.kind); if (d.ver) parts.push((d.kind === 'iPad' ? 'iPadOS ' : 'iOS ') + nice(d.ver));
    } else if (d.os === 'windows') {
      parts.push('Computer Windows' + (d.ver && !d.approx ? ' ' + d.ver : ''));
    } else if (d.os === 'macos') {
      parts.push(d.arch === 'arm64' ? 'Mac con processore Apple' : d.arch === 'x64' ? 'Mac con processore Intel' : 'Mac');
      if (d.ver) parts.push('macOS ' + Math.floor(d.ver));
    } else parts.push('Computer Linux');
    if (d.arch && d.os !== 'ios' && d.os !== 'macos') parts.push(ARCH[d.arch]);
    return parts.join(' · ');
  }

  // --- 2. Il file del sito va bene per questo dispositivo? ---
  function check(os, d, b) {
    if (!b || !b.url) return { state: 'none' };
    if (b.web) return { state: 'web' };   // versione web: va su qualsiasi browser
    if (d.os !== os) return { state: 'other' };
    if (d.ver && !d.approx && b.minOs && d.ver < b.minOs) return { state: 'old' };
    if (d.arch && b.arch && b.arch.indexOf(d.arch) === -1) {
      if ((os === 'windows' || os === 'macos') && d.arch === 'arm64' && b.arch.indexOf('x64') !== -1) return { state: 'emu' };
      if (os === 'android' && d.arch === 'x86' && b.arch.indexOf('x64') !== -1) return { state: 'arch' };
      return { state: 'arch' };
    }
    return { state: d.ver || d.arch || d.model ? 'ok' : 'likely' };
  }
  function size(n) { return n ? (n / 1048576).toFixed(1).replace('.', ',') + ' MB' : ''; }

  // I file ci sono davvero? Lo dicono /download/apk.json, /download/linux.json…, scritti da pubblica_sito.sh.
  // Il file vero sta su GitHub Releases: si accettano solo indirizzi che iniziano con cfg.releases.
  function loadInfo(os) {
    var b = builds[os];
    if (!b || !b.info) return Promise.resolve(null);
    b.pending = true;
    return getJSON(b.info, 4000).then(function (j) {
      b.pending = false;
      var host = cfg.releases || '';
      var ok = j && j.size >= 1000000 && typeof j.url === 'string' && host && j.url.indexOf(host) === 0 && !/[\s"'<>]/.test(j.url);
      if (!ok) { b.url = null; return null; }
      b.url = j.url; b.version = j.version; b.size = j.size; b.sha256 = j.sha256;
      if (os === 'android' && j.minSdk && SDK[j.minSdk]) b.minOs = SDK[j.minSdk];
      if (typeof j.requires === 'string') b.requires = j.requires.slice(0, 80);
      if (typeof j.file === 'string' && /^[\w.+-]{1,80}$/.test(j.file)) b.file = j.file;
      return j;
    });
  }
  var infos = Promise.all(Object.keys(builds).map(loadInfo));

  // --- 3. In alto: negozio ufficiale e download per il dispositivo di chi guarda ---
  var dev = { os: null }, top = null;
  var q = function (root, s) { return root.querySelector(s); };
  var dlg = document.getElementById('dlg');

  function versionText(b) {
    if (!b || !b.version) return '';
    var vv = String(b.version).split('+');
    return 'Versione ' + vv[0] + (vv[1] ? ' (build ' + vv[1] + ')' : '');
  }
  function facts(os, b) {
    if (b && b.web) return 'Niente da installare: si apre nel browser (Chrome, Firefox, Edge o Safari aggiornati).';
    var bits = [];
    if (os === 'android') bits.push('APK');
    var v = versionText(b); if (v) bits.push(v);
    if (b && b.size) bits.push(size(b.size));
    if (b && b.requires) bits.push(b.requires);
    else if (b && b.minOs) bits.push(OSN[os] + ' ' + nice(b.minOs) + ' o successivo');
    if (b && b.url && b.arch && os !== 'android') bits.push(b.arch.map(function (x) { return ARCH[x]; }).join(' e '));
    return bits.join(' · ');
  }
  function storeBadge(os) {
    if (!PLAT[os].store) return null;
    if (dev.os !== os) return null;   // Google Play solo su Android/Chromebook, App Store solo su iPhone/iPad
    var s = stores[os] || {};
    if (os === 'android') {
      var gp = document.querySelector('.store-src .gp');
      return gp ? gp.cloneNode(true) : null;
    }
    var a = el('a', 'gp ios');
    a.innerHTML = '<span><small>Scarica su</small><b>App Store</b></span>';
    if (s.url) { a.href = s.url; a.rel = 'noopener'; } else { a.setAttribute('aria-disabled', 'true'); a.appendChild(soon()); }
    return a;
  }
  // Messaggio di compatibilità (null = tutto a posto, non serve dire niente)
  function compatText(os, r) {
    var b = builds[os] || {};
    var who = deviceLabel(dev);
    if (r.state === 'old') return 'Il tuo dispositivo ha ' + OSN[os] + ' ' + nice(dev.ver) + ': StudentLab richiede ' + OSN[os] + ' ' + nice(b.minOs) + ' o successivo. Probabilmente non si installa.';
    if (r.state === 'arch') return 'Questa versione è per processori ' + (b.arch || []).map(function (x) { return ARCH[x]; }).join(' e ') + '; il tuo dispositivo ha un processore ' + (ARCH[dev.arch] || dev.arch) + '. Probabilmente non parte.';
    if (r.state === 'emu') return 'Sul tuo ' + who + ' funziona in modalità compatibilità: un po’ più lenta.';
    if (r.state === 'other') return dev.os ? 'Stai usando un dispositivo ' + OSN[dev.os] + ': qui non si installa. Puoi scaricarla e passarla su un telefono o tablet ' + PLAT[os].title + '.' : null;
    return null;
  }
  // Come si installa, passo per passo (finestra di dettaglio)
  var STEPS = {
    android: ['Tocca «Scarica l’APK»: il file arriva nella cartella Download.',
              'Aprilo dalla notifica del download o dall’app File.',
              'Se Android lo chiede, consenti «Installa app sconosciute» per il browser o per File.',
              'Tocca «Installa» e apri StudentLab. Quando esce una nuova versione l’app ti avvisa e ti riporta qui: la installi sopra e i dati restano.',
              'Se hai già StudentLab da Google Play non installare l’APK sopra: continua ad aggiornarla da Play.'],
    ios: ['StudentLab per iPhone e iPad arriverà sull’App Store dopo la versione Android.'],
    windows: ['Scarica il programma di installazione (.exe).',
              'Aprilo con un doppio clic e segui i passaggi.',
              'Se compare «Windows ha protetto il PC», scegli «Ulteriori informazioni» e poi «Esegui comunque».',
              'Trovi StudentLab nel menu Start.'],
    macos: ['Scarica il file .dmg e aprilo.',
            'Trascina StudentLab nella cartella Applicazioni.',
            'Al primo avvio fai clic con il tasto destro sull’icona e scegli «Apri».'],
    web: ['Tocca «Apri la versione web»: StudentLab si apre in questa scheda.',
          'Accedi con il tuo account, lo stesso dell’app.',
          'Se vuoi averla come un’app: in Chrome o Edge usa «Installa» nella barra degli indirizzi; su iPhone, in Safari, Condividi → «Aggiungi alla schermata Home».'],
    // I comandi non contengono il nome utente: ~ è la tua cartella personale e xdg-user-dir trova
    // la cartella dei download in qualsiasi lingua (Scaricati, Downloads…).
    linux: ['Premi «Scarica» qui sotto: l’archivio StudentLab-linux-x64.tar.gz arriva nella cartella dei download.',
            { t: 'Apri il terminale (Ctrl+Alt+T) ed entra nella cartella dei download:', c: 'cd "$(xdg-user-dir DOWNLOAD)"' },
            { t: 'Estrai l’archivio:', c: 'tar -xzf StudentLab-linux-x64.tar.gz' },
            { t: 'Installa StudentLab, senza sudo:', c: 'bash StudentLab/install_linux.sh' },
            'La trovi nel menu delle applicazioni e sulla Scrivania. Per aggiornarla ripeti i passaggi con la versione nuova: i dati restano.',
            { t: 'Per toglierla:', c: 'bash ~/.local/share/studentlab/install_linux.sh --rimuovi' }]
  };
  function risky(r) { return r.state === 'old' || r.state === 'arch'; }
  function startDownload(url) {
    var a = document.createElement('a'); a.href = url;
    if (url.indexOf('/') === 0) a.setAttribute('download', '');
    document.body.appendChild(a); a.click(); a.remove();
  }

  // Finestra di dettaglio: versione, requisiti, compatibilità, «Scarica». Se il file non è compatibile chiede conferma.
  function openDialog(os, warn) {
    if (!dlg || !dlg.showModal) { var bb = builds[os]; if (bb && bb.url) startDownload(bb.url); return; }
    var b = builds[os], r = check(os, dev, b);
    var icon = document.querySelector('.pl[data-os="' + os + '"] svg');
    var ic = q(dlg, '[data-icon]'); ic.textContent = ''; if (icon) ic.appendChild(icon.cloneNode(true));
    q(dlg, '[data-title]').textContent = !warn ? (os === 'web' ? 'StudentLab nel browser' : 'StudentLab per ' + PLAT[os].title)
      : r.state === 'other' ? 'Questa versione è per ' + PLAT[os].title : 'Il tuo dispositivo potrebbe non essere compatibile';
    q(dlg, '[data-what]').textContent = PLAT[os].what;
    var st = q(dlg, '[data-store]'); st.textContent = '';
    var badge = warn ? null : storeBadge(os);
    if (badge) st.appendChild(badge);
    st.hidden = !badge;
    var f = q(dlg, '[data-facts]'); f.textContent = '';
    var ok = b && b.url;
    if (ok) f.textContent = facts(os, b);
    else if (os === 'ios') f.textContent = 'Su iPhone e iPad le app si installano solo dall’App Store: la versione per iOS arriverà dopo quella Android.';
    else { f.appendChild(soon()); f.appendChild(document.createTextNode(os === 'android' ? ' Il file APK non è ancora pronto: arriverà a breve.' : ' La versione per ' + PLAT[os].title + ' non è ancora pronta.')); }
    var ol = q(dlg, '[data-steps]'); ol.textContent = '';
    if (!warn) (STEPS[os] || []).forEach(function (s) {
      if (typeof s === 'string') { ol.appendChild(el('li', null, s)); return; }
      var li = el('li', null, s.t);
      var box = el('div', 'cmd'), code = el('code', null, s.c), cp = el('button', 'copy', 'Copia');
      cp.type = 'button';
      cp.addEventListener('click', function () {
        var done = function () { cp.textContent = 'Copiato ✓'; setTimeout(function () { cp.textContent = 'Copia'; }, 1600); };
        if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(s.c).then(done, function () {});
        else { var r2 = document.createRange(); r2.selectNodeContents(code); var sl = window.getSelection(); sl.removeAllRanges(); sl.addRange(r2); }
      });
      box.appendChild(code); box.appendChild(cp); li.appendChild(box); ol.appendChild(li);
    });
    ol.hidden = warn || !ol.children.length || (os !== 'ios' && !ok);
    var c = q(dlg, '[data-compat]'), msg = ok ? compatText(os, r) : null;
    c.className = 'compat ' + (risky(r) ? 'no' : r.state === 'other' ? 'info' : 'yes');
    c.textContent = msg || (ok && dev.os === os ? '✓ Compatibile con il tuo dispositivo.' : '');
    if (risky(r)) c.textContent = '⚠ ' + c.textContent + ' Vuoi scaricarla lo stesso?';
    var go = q(dlg, '[data-go]');
    go.hidden = !ok;
    if (ok) {
      go.querySelector('span').textContent = b.web ? 'Apri la versione web' : risky(r) ? 'Scarica comunque' : (os === 'android' ? 'Scarica l’APK' : 'Scarica');
      go.className = 'btn ' + (risky(r) ? 'ghost' : 'gold');
      go.onclick = b.web ? function () { if (webAppLink().indexOf('intent:') === 0) openWebApp(); else window.location.href = webAppLink(); } : function () { startDownload(b.url); dlg.close(); };
    }
    q(dlg, '[data-cancel]').textContent = ok ? 'Annulla' : 'Chiudi';
    var sha = q(dlg, '[data-sha]'); sha.hidden = !(ok && b.sha256);
    if (ok && b.sha256) q(sha, 'code').textContent = b.sha256;
    dlg.showModal();
  }
  if (dlg) {
    q(dlg, '[data-cancel]').addEventListener('click', function () { dlg.close(); });
    q(dlg, '[data-x]').addEventListener('click', function () { dlg.close(); });
    dlg.addEventListener('click', function (ev) { if (ev.target === dlg) dlg.close(); });   // clic fuori dalla finestra
  }

  function renderTop() {
    var os = top, b = builds[os];
    var slot = q(rec, '[data-store]'); slot.textContent = '';
    var badge = storeBadge(os); if (badge) slot.appendChild(badge);
    slot.hidden = !badge;
    var btn = q(rec, '[data-direct-btn]'), meta = q(rec, '[data-meta]'), label = btn.querySelector('span');
    var old = btn.querySelector('.soon'); if (old) old.remove();
    meta.textContent = ''; btn.onclick = null;
    if (!b) { btn.hidden = true; }   // iPhone e iPad: solo l'App Store
    else if (b.url) {
      btn.hidden = false; btn.href = b.web ? webAppLink() : b.url; btn.removeAttribute('aria-disabled');
      if (b.url.indexOf('/') === 0 && !b.web) btn.setAttribute('download', ''); else btn.removeAttribute('download');
      label.textContent = b.web ? 'Apri la versione web' : os === 'android' ? 'Scarica l’APK' : 'Scarica per ' + PLAT[os].title;
      meta.textContent = facts(os, b);
      if (b.web) { btn.onclick = openWebApp; }
      else if (os === 'linux' || os === 'windows' || os === 'macos') {
        btn.onclick = function (ev) { ev.preventDefault(); openDialog(os, risky(check(os, dev, b))); };
      } else btn.onclick = function (ev) { var rr = check(os, dev, b); if (risky(rr) || (rr.state === 'other' && dev.os)) { ev.preventDefault(); openDialog(os, true); } };
    } else {
      btn.hidden = false; btn.removeAttribute('href'); btn.removeAttribute('download'); btn.setAttribute('aria-disabled', 'true');
      label.textContent = b.pending ? 'Controllo…' : (os === 'android' ? 'Scarica l’APK' : 'Scarica per ' + PLAT[os].title);
      if (!b.pending) btn.appendChild(soon());
    }
    // in basso gli altri dispositivi: quello in alto non si ripete
    document.querySelectorAll('.pl[data-os]').forEach(function (p) { p.hidden = p.getAttribute('data-os') === os; });
  }
  function tiles() {
    document.querySelectorAll('.pl[data-os]').forEach(function (p) {
      var os = p.getAttribute('data-os');
      var tag = p.querySelector('.tag');
      var s = stores[os] && stores[os].url, b = builds[os] && builds[os].url;
      tag.className = 'tag';
      tag.hidden = !!(s || b || (builds[os] && builds[os].pending));
      if (!tag.hidden) { tag.textContent = 'In arrivo'; tag.classList.add('wob'); }
    });
  }
  document.querySelectorAll('.pl[data-os]').forEach(function (p) {
    p.addEventListener('click', function (ev) { ev.preventDefault(); openDialog(p.getAttribute('data-os'), false); });
  });
  function fromHash() { var h = (location.hash || '').slice(1); return PLAT[h] ? h : null; }

  detect().then(function (d) {
    dev = d;
    top = fromHash() || (d.os && PLAT[d.os] ? d.os : 'android');   // in alto il dispositivo di chi guarda
    tiles(); renderTop();
    Promise.all([infos, remote]).then(function () { tiles(); renderTop(); });
  });
  window.addEventListener('hashchange', function () { var h = fromHash(); if (h) { top = h; renderTop(); } });
})();
