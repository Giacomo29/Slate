// Slate landing demo: Studio editor + device preview simulation.
(function () {
  'use strict';
  var PAGES = 2, SLOTS = 12;
  var $ = function (id) { return document.getElementById(id); };
  var studio = $('studio-grid'), device = $('device-grid'), picker = $('app-picker');
  var status = $('status'), hero = $('hero-device');
  var reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  var blank = function () { return new Array(SLOTS).fill(null); };
  var apps = {
    music: ['Music', '♫', '#a13f62'], terminal: ['Terminal', '›_', '#373d49'],
    browser: ['Browser', '◎', '#275cb3'], mail: ['Mail', '✉', '#236a9a'],
    calendar: ['Calendar', '▦', '#a94b38'], shortcuts: ['Shortcuts', '⌘', '#6246a6']
  };
  function app(key) {
    var values = apps[key];
    return { name: values[0], icon: values[1], color: values[2] };
  }
  var draft = [blank(), blank()];
  ['browser', 'music', 'terminal', 'shortcuts'].forEach(function (key, i) {
    draft[0][i] = app(key);
  });
  var synced = draft.map(function (page) { return page.slice(); });
  var selected = null, studioPage = 0, devicePage = 0;
  function say(msg) { if (status) status.textContent = msg; }
  function makeTile(app, onClick) {
    var tile = document.createElement('button');
    tile.className = 'tile';
    tile.type = 'button';
    var icon = document.createElement('span');
    icon.className = 'tile-icon';
    icon.textContent = app ? app.icon : '+';
    var label = document.createElement('span');
    label.className = 'tile-label';
    label.textContent = app ? app.name : 'Empty';
    if (app) tile.style.setProperty('--tile-color', app.color);
    tile.appendChild(icon); tile.appendChild(label);
    if (onClick) tile.addEventListener('click', onClick);
    return tile;
  }
  function renderStudio() {
    studio.innerHTML = '';
    draft[studioPage].forEach(function (app, i) {
      var tile = makeTile(app, function () {
        selected = { page: studioPage, slot: i };
        studio.querySelectorAll('.tile').forEach(function (button) {
          button.setAttribute('aria-pressed', String(button === tile));
        });
        say('Selected slot ' + (i + 1) + ' on page ' + (studioPage + 1));
      });
      tile.setAttribute('aria-pressed', String(Boolean(selected && selected.page === studioPage && selected.slot === i)));
      tile.setAttribute('aria-label', 'Slot ' + (i + 1) + ': ' + (app ? app.name : 'empty'));
      studio.appendChild(tile);
    });
    $('studio-page').textContent = (studioPage + 1) + ' / ' + PAGES;
  }
  function renderDevice() {
    device.innerHTML = '';
    synced[devicePage].forEach(function (app) {
      device.appendChild(makeTile(app, function () {
        say('Device simulation: ' + (app ? 'opening ' + app.name : 'empty slot'));
      }));
    });
    $('device-page').textContent = (devicePage + 1) + ' / ' + PAGES;
  }
  function bindPager(prevId, nextId, get, set) {
    $(prevId).addEventListener('click', function () { set((get() + PAGES - 1) % PAGES); });
    $(nextId).addEventListener('click', function () { set((get() + 1) % PAGES); });
  }
  bindPager('studio-prev', 'studio-next', function () { return studioPage; }, function (p) { studioPage = p; renderStudio(); });
  bindPager('device-prev', 'device-next', function () { return devicePage; }, function (p) { devicePage = p; renderDevice(); });

  function applyPicker() {
    if (!selected || selected.page !== studioPage) { say('Select a Studio tile on this page first.'); return; }
    var next = app(picker.value);
    var name = next.name;
    draft[studioPage][selected.slot] = next;
    say('Draft updated: ' + name + ' (unsynced)');
    renderStudio();
  }
  $('add-app').addEventListener('click', applyPicker);

  $('sync').addEventListener('click', function () {
    synced = draft.map(function (page) { return page.slice(); });
    renderDevice();
    say('Synced both pages to device.');
  });

  var scrollTilt = 12, scrollTurn = -18;
  var orbit = { yaw: 0, pitch: 0, pointer: null, x: 0, y: 0 };
  function applyOrbit() {
    if (!hero) return;
    hero.style.transform = 'rotateX(' + (scrollTilt + orbit.pitch).toFixed(2) + 'deg) ' +
      'rotateY(' + (scrollTurn + orbit.yaw).toFixed(2) + 'deg)';
  }
  function onScroll() {
    if (!hero) return;
    if (reduceMotion.matches) {
      scrollTilt = 12; scrollTurn = -18;
      return;
    }
    var max = Math.max(1, hero.closest('.hero').offsetHeight);
    var t = Math.min(1, (window.scrollY || 0) / max);
    scrollTilt = 12 - t * 24; scrollTurn = -18 + t * 76;
    hero.style.setProperty('--tilt', scrollTilt.toFixed(2) + 'deg');
    hero.style.setProperty('--turn', scrollTurn.toFixed(2) + 'deg');
    applyOrbit();
  }
  window.addEventListener('scroll', onScroll, { passive: true });
  if (reduceMotion.addEventListener) {
    reduceMotion.addEventListener('change', function () {
      if (reduceMotion.matches && hero) {
        hero.style.removeProperty('--tilt'); hero.style.removeProperty('--turn');
        scrollTilt = 12; scrollTurn = -18;
        if (orbit.yaw || orbit.pitch) applyOrbit();
        else hero.style.removeProperty('transform');
      } else onScroll();
    });
  }

  if (hero) {
    hero.removeAttribute('aria-hidden');
    hero.setAttribute('tabindex', '0');
    hero.setAttribute('role', 'img');
    hero.setAttribute('aria-label', 'Slate device preview. Drag or use arrow keys to orbit; press Home to reset the view.');
    hero.addEventListener('pointerdown', function (event) {
      if (event.button !== 0 || orbit.pointer !== null) return;
      orbit.pointer = event.pointerId;
      orbit.x = event.clientX; orbit.y = event.clientY;
      hero.setPointerCapture(event.pointerId);
      hero.classList.add('is-dragging');
      if (event.pointerType === 'mouse') hero.focus({ preventScroll: true });
    });
    hero.addEventListener('pointermove', function (event) {
      if (event.pointerId !== orbit.pointer) return;
      orbit.yaw += (event.clientX - orbit.x) * 0.4;
      orbit.pitch = Math.max(-60, Math.min(60, orbit.pitch - (event.clientY - orbit.y) * 0.3));
      orbit.x = event.clientX; orbit.y = event.clientY;
      applyOrbit();
    });
    function endOrbit(event) {
      if (event.pointerId !== orbit.pointer) return;
      orbit.pointer = null;
      hero.classList.remove('is-dragging');
    }
    hero.addEventListener('pointerup', endOrbit);
    hero.addEventListener('pointercancel', endOrbit);
    hero.addEventListener('lostpointercapture', endOrbit);
    hero.addEventListener('keydown', function (event) {
      var step = event.shiftKey ? 12 : 4;
      if (event.key === 'ArrowLeft') orbit.yaw -= step;
      else if (event.key === 'ArrowRight') orbit.yaw += step;
      else if (event.key === 'ArrowUp') orbit.pitch = Math.min(60, orbit.pitch + step);
      else if (event.key === 'ArrowDown') orbit.pitch = Math.max(-60, orbit.pitch - step);
      else if (event.key === 'Home') { orbit.yaw = 0; orbit.pitch = 0; }
      else return;
      event.preventDefault();
      applyOrbit();
    });
  }

  var touchStart;
  device.addEventListener('touchstart', function (event) { touchStart = event.changedTouches[0]; }, { passive: true });
  device.addEventListener('touchend', function (event) {
    if (!touchStart) return;
    var touch = event.changedTouches[0];
    var distance = touch.clientX - touchStart.clientX;
    if (Math.abs(distance) > 48 && Math.abs(distance) > Math.abs(touch.clientY - touchStart.clientY)) {
      $(distance < 0 ? 'device-next' : 'device-prev').click();
    }
    touchStart = null;
  }, { passive: true });
  renderStudio(); renderDevice(); onScroll();
  say('Ready: pick a tile, add apps, then sync.');
})();
