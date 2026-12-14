// Vòng vẽ của bản macOS: nhận số liệu từ app Swift (window.hud.push), chạy Animator và gọi drawHud của bản
// Ubuntu, giống _onSample() trong system-hud/core.js.
'use strict';

(() => {
    const {drawHud, Animator} = window.HudLib;
    const HISTORY = 60; // khớp HISTORY trong sensors.js
    const canvas = document.getElementById('hud');
    const cr = new Cairo.Context(canvas);

    let cfg = {theme: 'orbital', intervalMs: 5000, animMs: 5000, fps: 10};
    const animator = new Animator(cfg.animMs);
    let display = null;
    let frameId = 0;
    let fontsReady = false;

    function resize() {
        const dpr = window.devicePixelRatio || 1;
        const w = Math.round(window.innerWidth * dpr), h = Math.round(window.innerHeight * dpr);
        if (canvas.width !== w || canvas.height !== h) {
            canvas.width = w;
            canvas.height = h;
        }
    }

    function paint() {
        if (!display || !fontsReady)
            return;
        resize();
        try {
            // vẽ theo pixel thật: drawHud tự co giãn theo bề rộng thiết kế 480
            drawHud(cr, canvas.width, canvas.height, display, cfg.theme);
        } catch (e) {
            window.webkit?.messageHandlers?.log?.postMessage(`draw: ${e.message}\n${e.stack}`);
        }
    }

    function stopFrames() {
        if (frameId) {
            clearInterval(frameId);
            frameId = 0;
        }
    }

    function push(state) {
        state.historySeconds = HISTORY * cfg.intervalMs / 1000;
        const now = performance.now();
        if (cfg.animMs > 0) {
            animator.push(state, now);
            display = animator.frame(now);
        } else {
            display = Object.assign(state, {shift: 0});
        }
        paint();
        if (cfg.animMs > 0 && !frameId) {
            frameId = setInterval(() => {
                display = animator.frame(performance.now());
                paint();
                if (!animator.running)
                    stopFrames();
            }, Math.round(1000 / Math.max(1, cfg.fps)));
        }
    }

    function config(c) {
        const oldFps = cfg.fps;
        cfg = Object.assign({}, cfg, c);
        animator.duration = cfg.animMs;
        if (cfg.fps !== oldFps)
            stopFrames();
        paint();
    }

    window.addEventListener('resize', paint);
    window.hud = {push, config};

    // Chờ font nhúng nạp xong rồi mới vẽ, tránh khung đầu dùng font dự phòng
    const faces = ['300 12px HudSans', '400 12px HudSans', '500 12px HudSans', '500 12px HudSansSemiCond',
        '500 12px HudMonoCond'];
    Promise.all(faces.map(f => document.fonts.load(f))).catch(() => {}).then(() => {
        fontsReady = true;
        paint();
        window.webkit?.messageHandlers?.ready?.postMessage('ready');
    });
})();
