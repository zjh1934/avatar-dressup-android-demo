/* 写实捏人换装原型 · M1 可玩壳
 * 纯本地运行：three.js r128 已随包打入 assets，不请求任何远程资源。
 * 本文件里的角色与场景为程序化占位几何，用于验证交互与中端机帧率。
 */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var canvas = $('stage');
  var fpsEl = $('fps');

  var renderer = new THREE.WebGLRenderer({
    canvas: canvas, antialias: true, preserveDrawingBuffer: true
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setClearColor(0x9fc7e8, 1);

  var scene = new THREE.Scene();
  scene.fog = new THREE.Fog(0x9fc7e8, 26, 66);
  var camera = new THREE.PerspectiveCamera(55, 1, 0.1, 200);

  scene.add(new THREE.HemisphereLight(0xffffff, 0x6d7a58, 0.92));
  var sun = new THREE.DirectionalLight(0xfff1dc, 0.85);
  sun.position.set(14, 22, 9);
  scene.add(sun);

  /* ---------- 世界：约 60m × 60m 庭院 ---------- */
  var ground = new THREE.Mesh(
    new THREE.PlaneGeometry(60, 60),
    new THREE.MeshStandardMaterial({ color: 0x8d9a76, roughness: 1 })
  );
  ground.rotation.x = -Math.PI / 2;
  scene.add(ground);

  var path = new THREE.Mesh(
    new THREE.PlaneGeometry(4, 46),
    new THREE.MeshStandardMaterial({ color: 0xc8bda3, roughness: 1 })
  );
  path.rotation.x = -Math.PI / 2;
  path.position.y = 0.012;
  scene.add(path);

  var trunkGeo = new THREE.CylinderGeometry(0.16, 0.23, 2.1, 6);
  var leafGeo = new THREE.ConeGeometry(1.05, 2.5, 7);
  var trunkMat = new THREE.MeshStandardMaterial({ color: 0x6b5138, roughness: 1 });
  var leafMat = new THREE.MeshStandardMaterial({ color: 0x4f7a48, roughness: 1 });
  var leafMat2 = new THREE.MeshStandardMaterial({ color: 0x5f8b4e, roughness: 1 });

  var seed = 20261204;
  function rnd() { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; }
  for (var i = 0; i < 20; i++) {
    var tx = (rnd() - 0.5) * 52;
    var tz = (rnd() - 0.5) * 52;
    if (Math.abs(tx) < 3.5) tx += (tx >= 0 ? 5 : -5);
    var t = new THREE.Mesh(trunkGeo, trunkMat);
    t.position.set(tx, 1.05, tz);
    scene.add(t);
    var c = new THREE.Mesh(leafGeo, i % 3 === 0 ? leafMat2 : leafMat);
    c.position.set(tx, 3.0, tz);
    c.scale.setScalar(0.8 + rnd() * 0.5);
    scene.add(c);
  }

  var wallMat = new THREE.MeshStandardMaterial({ color: 0xb9b0a0, roughness: 1 });
  var wall = new THREE.Mesh(new THREE.BoxGeometry(58, 2.6, 0.5), wallMat);
  wall.position.set(0, 1.3, -29);
  scene.add(wall);
  var wall2 = new THREE.Mesh(new THREE.BoxGeometry(0.5, 2.6, 58), wallMat);
  wall2.position.set(-29, 1.3, 0);
  scene.add(wall2);
  var wall3 = wall2.clone(); wall3.position.x = 29; scene.add(wall3);

  /* ---------- 角色：共享同一套变换的模块化部件 ---------- */
  var avatar = new THREE.Group();
  scene.add(avatar);

  var skinMat = new THREE.MeshStandardMaterial({ color: 0xe8b89b, roughness: 0.78 });
  var topMat = new THREE.MeshStandardMaterial({ color: 0xf2f0e9, roughness: 0.85 });
  var bottomMat = new THREE.MeshStandardMaterial({ color: 0x3b4a5a, roughness: 0.9 });
  var shoeMat = new THREE.MeshStandardMaterial({ color: 0x2b2b2b, roughness: 0.9 });
  var hairMat = new THREE.MeshStandardMaterial({ color: 0x33261f, roughness: 0.8 });
  var whiteMat = new THREE.MeshStandardMaterial({ color: 0xf7f7f2, roughness: 0.5 });
  var pupilMat = new THREE.MeshStandardMaterial({ color: 0x2a211c, roughness: 0.4 });
  var mouthMat = new THREE.MeshStandardMaterial({ color: 0xa86a63, roughness: 0.8 });

  var head = new THREE.Mesh(new THREE.SphereGeometry(0.62, 20, 14), skinMat);
  head.position.set(0, 3.02, 0);
  avatar.add(head);

  var jaw = new THREE.Mesh(new THREE.SphereGeometry(0.5, 16, 12), skinMat);
  jaw.position.set(0, 2.79, 0.05);
  jaw.scale.set(1, 0.62, 0.95);
  avatar.add(jaw);

  var eyeGeo = new THREE.SphereGeometry(0.095, 10, 8);
  var eyeL = new THREE.Mesh(eyeGeo, whiteMat);
  var eyeR = new THREE.Mesh(eyeGeo, whiteMat);
  var pupGeo = new THREE.SphereGeometry(0.048, 8, 6);
  var pupL = new THREE.Mesh(pupGeo, pupilMat);
  var pupR = new THREE.Mesh(pupGeo, pupilMat);
  [eyeL, eyeR, pupL, pupR].forEach(function (m) { avatar.add(m); });

  var nose = new THREE.Mesh(new THREE.ConeGeometry(0.11, 0.3, 8), skinMat);
  nose.rotation.x = Math.PI / 2;
  avatar.add(nose);

  var mouth = new THREE.Mesh(new THREE.BoxGeometry(0.32, 0.055, 0.05), mouthMat);
  avatar.add(mouth);

  var torso = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.42, 1.25, 12), topMat);
  torso.position.y = 1.98;
  avatar.add(torso);

  var hips = new THREE.Mesh(new THREE.CylinderGeometry(0.43, 0.43, 0.42, 12), bottomMat);
  hips.position.y = 1.22;
  avatar.add(hips);

  var legGeo = new THREE.CylinderGeometry(0.17, 0.135, 1.05, 8);
  var legL = new THREE.Mesh(legGeo, bottomMat);
  var legR = new THREE.Mesh(legGeo, bottomMat);
  avatar.add(legL); avatar.add(legR);

  var shoeGeo = new THREE.BoxGeometry(0.33, 0.16, 0.5);
  var shoeL = new THREE.Mesh(shoeGeo, shoeMat);
  var shoeR = new THREE.Mesh(shoeGeo, shoeMat);
  avatar.add(shoeL); avatar.add(shoeR);

  var armGeo = new THREE.CylinderGeometry(0.13, 0.11, 0.98, 8);
  var armL = new THREE.Mesh(armGeo, skinMat);
  var armR = new THREE.Mesh(armGeo, skinMat);
  avatar.add(armL); avatar.add(armR);

  /* 三套发型，靠 visible 切换，等价于换装槽位 */
  function makeHairGroup(kind) {
    var g = new THREE.Group();
    var cap = new THREE.Mesh(new THREE.SphereGeometry(0.655, 18, 12), hairMat);
    cap.scale.set(1.02, 0.72, 1.02);
    cap.position.y = 3.22;
    g.add(cap);
    if (kind === 'long') {
      [-1, 1].forEach(function (s) {
        var strand = new THREE.Mesh(new THREE.BoxGeometry(0.3, 1.15, 0.42), hairMat);
        strand.position.set(s * 0.46, 2.72, -0.06);
        g.add(strand);
      });
    } else if (kind === 'pony') {
      var tail = new THREE.Mesh(new THREE.SphereGeometry(0.26, 12, 10), hairMat);
      tail.position.set(0, 2.84, -0.62);
      tail.scale.set(1, 1.5, 1);
      g.add(tail);
    }
    avatar.add(g);
    return g;
  }
  var hairs = {
    short: makeHairGroup('short'),
    long: makeHairGroup('long'),
    pony: makeHairGroup('pony')
  };

  /* ---------- 捏脸参数：15 个滑条 ---------- */
  var PARAMS = [
    { k: 'faceWidth', n: '脸宽', min: 0.80, max: 1.30, v: 1.00 },
    { k: 'faceLength', n: '脸长', min: 0.85, max: 1.25, v: 1.00 },
    { k: 'jawWidth', n: '下颌', min: 0.75, max: 1.30, v: 1.00 },
    { k: 'cheek', n: '颧骨', min: 0.85, max: 1.20, v: 1.00 },
    { k: 'eyeGap', n: '眼距', min: 0.70, max: 1.40, v: 1.00 },
    { k: 'eyeHeight', n: '眼高', min: 0.90, max: 1.10, v: 1.00 },
    { k: 'eyeSize', n: '眼大小', min: 0.70, max: 1.40, v: 1.00 },
    { k: 'noseHeight', n: '鼻高', min: 0.60, max: 1.60, v: 1.00 },
    { k: 'noseWidth', n: '鼻宽', min: 0.70, max: 1.40, v: 1.00 },
    { k: 'mouthWidth', n: '嘴宽', min: 0.70, max: 1.40, v: 1.00 },
    { k: 'height', n: '身高', min: 0.88, max: 1.16, v: 1.00 },
    { k: 'weight', n: '胖瘦', min: 0.80, max: 1.30, v: 1.00 },
    { k: 'legLength', n: '腿长', min: 0.85, max: 1.20, v: 1.00 },
    { k: 'shoulder', n: '肩宽', min: 0.85, max: 1.25, v: 1.00 },
    { k: 'skin', n: '肤色', min: 0.00, max: 1.00, v: 0.45 }
  ];
  var state = {};
  PARAMS.forEach(function (p) { state[p.k] = p.v; });

  function apply(k, v) {
    state[k] = v;
    var eyeX = 0.19 * state.eyeGap;
    var eyeY = 3.12 * state.eyeHeight;

    head.scale.set(state.faceWidth, state.faceLength, state.cheek);
    jaw.scale.set(state.jawWidth, 0.62 * state.faceLength, 0.95);

    eyeL.position.set(-eyeX, eyeY, 0.53);
    eyeR.position.set(eyeX, eyeY, 0.53);
    eyeL.scale.setScalar(state.eyeSize);
    eyeR.scale.setScalar(state.eyeSize);
    pupL.position.set(-eyeX, eyeY, 0.60);
    pupR.position.set(eyeX, eyeY, 0.60);
    pupL.scale.setScalar(state.eyeSize);
    pupR.scale.setScalar(state.eyeSize);

    nose.position.set(0, 2.97, 0.60 + 0.12 * (state.noseHeight - 1));
    nose.scale.set(state.noseWidth, state.noseHeight, state.noseWidth);

    mouth.position.set(0, 2.70, 0.52);
    mouth.scale.set(state.mouthWidth, 1, 1);

    avatar.scale.y = state.height;
    torso.scale.set(state.weight, 1, state.weight);
    hips.scale.set(state.weight, 1, state.weight);

    var leg = state.legLength;
    legL.scale.y = leg; legR.scale.y = leg;
    legL.position.set(-0.22, 0.55 * leg, 0);
    legR.position.set(0.22, 0.55 * leg, 0);
    shoeL.position.set(-0.22, 0.09, 0.10);
    shoeR.position.set(0.22, 0.09, 0.10);
    torso.position.y = 1.98 * leg;
    hips.position.y = 1.22 * leg;
    head.position.y = 3.02 + (leg - 1) * 1.4;
    jaw.position.y = 2.79 + (leg - 1) * 1.4;
    nose.position.y += (leg - 1) * 1.4;
    mouth.position.y += (leg - 1) * 1.4;
    eyeL.position.y += (leg - 1) * 1.4;
    eyeR.position.y += (leg - 1) * 1.4;
    pupL.position.y += (leg - 1) * 1.4;
    pupR.position.y += (leg - 1) * 1.4;
    Object.keys(hairs).forEach(function (h) {
      hairs[h].position.y = (leg - 1) * 1.4;
    });

    armL.position.set(-0.60 * state.shoulder, 1.98 * leg, 0);
    armR.position.set(0.60 * state.shoulder, 1.98 * leg, 0);

    // 肤色：0=偏白 1=偏深，保持同一色相带
    var l = 0.78 - state.skin * 0.34;
    skinMat.color.setHSL(0.075, 0.42, l);
  }
  PARAMS.forEach(function (p) { apply(p.k, p.v); });

  /* ---------- 换装：8 套预设 + 4 个独立槽位 ---------- */
  var OUTFITS = [
    { n: '日常白T', top: 0xf2f0e9, bottom: 0x3b4a5a, shoe: 0x2b2b2b, hair: 'short' },
    { n: '城市通勤', top: 0x2f4a63, bottom: 0x222b33, shoe: 0x4a3527, hair: 'short' },
    { n: '周末卫衣', top: 0xb85c48, bottom: 0x4a5160, shoe: 0xe8e4d8, hair: 'pony' },
    { n: '户外夹克', top: 0x4c6b4a, bottom: 0x6b6152, shoe: 0x33291f, hair: 'long' },
    { n: '夜行黑', top: 0x1e2228, bottom: 0x1e2228, shoe: 0x15181c, hair: 'long' },
    { n: '奶油针织', top: 0xe6d6bd, bottom: 0x8a6f5c, shoe: 0x6b4a35, hair: 'pony' },
    { n: '学院蓝', top: 0x6f92b8, bottom: 0xd9d2c2, shoe: 0x3a3f52, hair: 'short' },
    { n: '暖冬大衣', top: 0x8c5b4b, bottom: 0x333b44, shoe: 0x2a211c, hair: 'long' }
  ];
  var TOPS = [
    { n: '米白', c: 0xf2f0e9 }, { n: '藏蓝', c: 0x2f4a63 },
    { n: '砖红', c: 0xb85c48 }, { n: '军绿', c: 0x4c6b4a },
    { n: '炭黑', c: 0x1e2228 }, { n: '雾蓝', c: 0x6f92b8 }
  ];
  var BOTTOMS = [
    { n: '深灰', c: 0x3b4a5a }, { n: '牛仔', c: 0x4a5160 },
    { n: '卡其', c: 0x6b6152 }, { n: '墨黑', c: 0x222b33 },
    { n: '米色', c: 0xd9d2c2 }, { n: '棕', c: 0x8a6f5c }
  ];
  var SHOES = [
    { n: '黑', c: 0x2b2b2b }, { n: '白', c: 0xe8e4d8 },
    { n: '棕', c: 0x4a3527 }, { n: '深蓝', c: 0x3a3f52 },
    { n: '灰', c: 0x6a6f72 }
  ];
  var HAIRS = [
    { n: '短发', c: 0x33261f, k: 'short' }, { n: '长发', c: 0x241a16, k: 'long' },
    { n: '马尾', c: 0x5a3a26, k: 'pony' }
  ];

  function setHair(kind) {
    Object.keys(hairs).forEach(function (h) { hairs[h].visible = (h === kind); });
  }
  function setOutfit(o) {
    topMat.color.setHex(o.top);
    bottomMat.color.setHex(o.bottom);
    shoeMat.color.setHex(o.shoe);
    var hc = HAIRS.filter(function (h) { return h.k === o.hair; })[0];
    if (hc) hairMat.color.setHex(hc.c);
    setHair(o.hair);
  }
  setOutfit(OUTFITS[0]);

  /* ---------- UI 构建 ---------- */
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }
  function title(text) { return el('div', 'panel-title', text); }

  var facePanel = $('facePanel');
  facePanel.appendChild(title('捏脸 · 15 项滑条（拖动即时生效，退出前保持）'));
  PARAMS.forEach(function (p) {
    var row = el('div', 'row');
    var lab = el('label', '', p.n);
    var input = document.createElement('input');
    input.type = 'range';
    input.min = String(p.min); input.max = String(p.max);
    input.step = '0.01'; input.value = String(p.v);
    var val = el('span', 'val', Number(p.v).toFixed(2));
    input.addEventListener('input', function () {
      var v = parseFloat(input.value);
      apply(p.k, v);
      val.textContent = v.toFixed(2);
    });
    row.appendChild(lab); row.appendChild(input); row.appendChild(val);
    facePanel.appendChild(row);
  });

  var outfitPanel = $('outfitPanel');
  outfitPanel.appendChild(title('一键套装 · 8 套'));
  var presetWrap = el('div', 'chips');
  OUTFITS.forEach(function (o, idx) {
    var b = el('button', 'chip' + (idx === 0 ? ' on' : ''), o.n);
    b.type = 'button';
    b.addEventListener('click', function () {
      setOutfit(o);
      Array.prototype.forEach.call(presetWrap.children, function (c) { c.classList.remove('on'); });
      b.classList.add('on');
    });
    presetWrap.appendChild(b);
  });
  outfitPanel.appendChild(presetWrap);

  function swatchRow(name, list, onPick) {
    outfitPanel.appendChild(title(name));
    var wrap = el('div', 'chips');
    list.forEach(function (item) {
      var b = el('button', 'chip');
      b.type = 'button';
      var dot = el('span', 'swatch');
      dot.style.background = '#' + ('000000' + item.c.toString(16)).slice(-6);
      b.appendChild(dot);
      b.appendChild(document.createTextNode(item.n));
      b.addEventListener('click', function () { onPick(item); });
      wrap.appendChild(b);
    });
    outfitPanel.appendChild(wrap);
  }
  swatchRow('上衣槽位', TOPS, function (x) { topMat.color.setHex(x.c); });
  swatchRow('下装槽位', BOTTOMS, function (x) { bottomMat.color.setHex(x.c); });
  swatchRow('鞋履槽位', SHOES, function (x) { shoeMat.color.setHex(x.c); });
  swatchRow('发型槽位', HAIRS, function (x) { hairMat.color.setHex(x.c); setHair(x.k); });

  var tabs = $('tabs');
  var panel = $('panel');
  Array.prototype.forEach.call(tabs.querySelectorAll('button'), function (b) {
    b.addEventListener('click', function () {
      var t = b.getAttribute('data-tab');
      Array.prototype.forEach.call(tabs.querySelectorAll('button'), function (x) { x.classList.remove('active'); });
      panel.classList.remove('collapsed');
      if (t === 'none') {
        panel.classList.add('collapsed');
      } else {
        b.classList.add('active');
        $('facePanel').classList.toggle('hidden', t !== 'face');
        $('outfitPanel').classList.toggle('hidden', t !== 'outfit');
      }
      setTimeout(resize, 60);
    });
  });

  /* ---------- 输入：左摇杆走动、右侧拖动转视角 ---------- */
  var joy = $('joy'), knob = $('knob');
  var joyVec = { x: 0, y: 0 }, joyId = null;
  function joyReset() { joyVec.x = 0; joyVec.y = 0; knob.style.transform = 'translate(0px, 0px)'; }
  function joyMove(t) {
    var r = joy.getBoundingClientRect();
    var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
    var dx = t.clientX - cx, dy = t.clientY - cy;
    var R = r.width / 2 - 6;
    var len = Math.sqrt(dx * dx + dy * dy);
    if (len > R) { dx = dx / len * R; dy = dy / len * R; }
    joyVec.x = dx / R;
    joyVec.y = -dy / R;
    knob.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
  }
  joy.addEventListener('touchstart', function (e) {
    e.preventDefault();
    var t = e.changedTouches[0]; joyId = t.identifier; joyMove(t);
  }, { passive: false });
  joy.addEventListener('touchmove', function (e) {
    e.preventDefault();
    for (var i = 0; i < e.changedTouches.length; i++) {
      if (e.changedTouches[i].identifier === joyId) joyMove(e.changedTouches[i]);
    }
  }, { passive: false });
  ['touchend', 'touchcancel'].forEach(function (ev) {
    joy.addEventListener(ev, function (e) {
      for (var i = 0; i < e.changedTouches.length; i++) {
        if (e.changedTouches[i].identifier === joyId) { joyId = null; joyReset(); }
      }
    }, { passive: false });
  });

  var azim = 0.35, elev = 0.30, dist = 7.6;
  var viewId = null, lastX = 0, lastY = 0;
  canvas.addEventListener('touchstart', function (e) {
    var t = e.changedTouches[0];
    if (t.clientX < window.innerWidth * 0.42) return; // 左侧归摇杆
    viewId = t.identifier; lastX = t.clientX; lastY = t.clientY;
    e.preventDefault();
  }, { passive: false });
  canvas.addEventListener('touchmove', function (e) {
    if (viewId === null) return;
    for (var i = 0; i < e.changedTouches.length; i++) {
      var t = e.changedTouches[i];
      if (t.identifier !== viewId) continue;
      azim -= (t.clientX - lastX) * 0.006;
      elev = Math.max(-0.05, Math.min(0.75, elev + (t.clientY - lastY) * 0.004));
      lastX = t.clientX; lastY = t.clientY;
    }
    e.preventDefault();
  }, { passive: false });
  ['touchend', 'touchcancel'].forEach(function (ev) {
    canvas.addEventListener(ev, function (e) {
      for (var i = 0; i < e.changedTouches.length; i++) {
        if (e.changedTouches[i].identifier === viewId) viewId = null;
      }
    }, { passive: false });
  });

  /* ---------- 拍照 ---------- */
  var overlay = $('shotOverlay');
  $('shot').addEventListener('click', function () {
    renderer.render(scene, camera);
    $('shotImg').src = renderer.domElement.toDataURL('image/png');
    overlay.classList.add('show');
  });
  $('closeShot').addEventListener('click', function () { overlay.classList.remove('show'); });

  /* ---------- 尺寸与主循环 ---------- */
  function resize() {
    var w = canvas.clientWidth || window.innerWidth;
    var h = canvas.clientHeight || Math.max(240, window.innerHeight * 0.5);
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  window.addEventListener('resize', resize);
  resize();

  var frames = 0, last = (window.performance || Date).now();
  function frame(now) {
    var speed = 0.10;
    avatar.position.x += (-joyVec.y * Math.sin(azim) + joyVec.x * Math.cos(azim)) * speed;
    avatar.position.z += (-joyVec.y * Math.cos(azim) - joyVec.x * Math.sin(azim)) * speed;
    avatar.position.x = Math.max(-27, Math.min(27, avatar.position.x));
    avatar.position.z = Math.max(-27, Math.min(27, avatar.position.z));

    var swing = Math.sin(now * 0.003) * 0.10;
    armL.rotation.z = swing;
    armR.rotation.z = -swing;

    var horiz = dist * Math.cos(elev);
    camera.position.set(
      avatar.position.x + Math.sin(azim) * horiz,
      2.3 + Math.sin(elev) * dist,
      avatar.position.z + Math.cos(azim) * horiz
    );
    camera.lookAt(avatar.position.x, 2.0, avatar.position.z);

    renderer.render(scene, camera);

    frames++;
    if (now - last >= 1000) {
      fpsEl.textContent = frames + ' FPS';
      frames = 0; last = now;
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
})();
