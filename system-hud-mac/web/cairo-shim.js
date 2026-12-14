// Lớp giả Cairo + Pango + PangoCairo trên Canvas 2D, đủ cho hud.js của bản Ubuntu chạy nguyên văn trong WebView.
// Chỉ cài những hàm hud.js dùng. Khác biệt chính giữa Cairo và Canvas được xử lý ở đây:
//  - fill/stroke/clip của Cairo xoá path, của Canvas thì không -> gọi beginPath sau đó.
//  - newSubPath: cung tròn kế tiếp không nối từ điểm hiện tại.
//  - layout_path (chữ thành path) -> ghi nhớ chữ, vẽ bằng fillText/strokeText khi fill/stroke.
/* exported Cairo, Pango, PangoCairo */
'use strict';

const Cairo = (() => {
    const Operator = {CLEAR: 0, SOURCE: 1, OVER: 2};
    const LineCap = {BUTT: 0, ROUND: 1, SQUARE: 2};
    const LineJoin = {MITER: 0, ROUND: 1, BEVEL: 2};
    const Format = {ARGB32: 0};
    const CAPS = ['butt', 'round', 'square'];
    const JOINS = ['miter', 'round', 'bevel'];
    const css = (r, g, b, a = 1) =>
        `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;

    class Gradient {
        constructor(make) {
            this._make = make; // ctx -> CanvasGradient
            this._stops = [];
        }
        addColorStopRGBA(off, r, g, b, a = 1) {
            this._stops.push([Math.max(0, Math.min(1, off)), css(r, g, b, a)]);
        }
        addColorStopRGB(off, r, g, b) {
            this.addColorStopRGBA(off, r, g, b, 1);
        }
        build(ctx) {
            const gr = this._make(ctx);
            for (const [o, c] of this._stops)
                gr.addColorStop(o, c);
            return gr;
        }
    }
    class LinearGradient extends Gradient {
        constructor(x0, y0, x1, y1) {
            super(ctx => ctx.createLinearGradient(x0, y0, x1, y1));
        }
    }
    class RadialGradient extends Gradient {
        constructor(cx0, cy0, r0, cx1, cy1, r1) {
            super(ctx => ctx.createRadialGradient(cx0, cy0, Math.max(0, r0), cx1, cy1, Math.max(0, r1)));
        }
    }

    class ImageSurface {
        constructor(format, w, h) {
            this.canvas = document.createElement('canvas');
            this.canvas.width = Math.max(1, w);
            this.canvas.height = Math.max(1, h);
        }
    }

    class Context {
        constructor(target) {
            // target: ImageSurface hoặc HTMLCanvasElement
            const canvas = target instanceof ImageSurface ? target.canvas : target;
            this.ctx = canvas.getContext('2d');
            this.canvas = canvas;
            this._noPoint = true;
            this._cx = 0;
            this._cy = 0;
            this._src = null; // {surface, x, y} khi nguồn là ảnh
            this._texts = []; // chữ đã thêm vào path bằng layout_path
            this._stack = [];
            this.ctx.beginPath();
        }
        $dispose() {}

        // ---- trạng thái
        save() {
            this.ctx.save();
            this._stack.push(this._src);
        }
        restore() {
            this.ctx.restore();
            this._src = this._stack.pop() ?? null;
        }
        scale(sx, sy) {
            this.ctx.scale(sx, sy);
        }
        translate(x, y) {
            this.ctx.translate(x, y);
        }
        rotate(a) {
            this.ctx.rotate(a);
        }
        setSourceRGBA(r, g, b, a = 1) {
            this._src = null;
            this.ctx.fillStyle = this.ctx.strokeStyle = css(r, g, b, a);
        }
        setSourceRGB(r, g, b) {
            this.setSourceRGBA(r, g, b, 1);
        }
        setSource(pattern) {
            this._src = null;
            this.ctx.fillStyle = this.ctx.strokeStyle = pattern.build(this.ctx);
        }
        setSourceSurface(surface, x, y) {
            this._src = {surface, x, y};
        }
        setLineWidth(w) {
            this.ctx.lineWidth = w;
        }
        setLineCap(c) {
            this.ctx.lineCap = CAPS[c] ?? 'butt';
        }
        setLineJoin(j) {
            this.ctx.lineJoin = JOINS[j] ?? 'miter';
        }
        setDash(arr, offset = 0) {
            this.ctx.setLineDash(arr ?? []);
            this.ctx.lineDashOffset = offset;
        }
        setOperator(op) {
            this._op = op;
            this.ctx.globalCompositeOperation = op === Operator.SOURCE ? 'copy' : 'source-over';
        }

        // ---- path
        newPath() {
            this.ctx.beginPath();
            this._texts = [];
            this._noPoint = true;
        }
        newSubPath() {
            this._noPoint = true;
        }
        moveTo(x, y) {
            this.ctx.moveTo(x, y);
            this._cx = x;
            this._cy = y;
            this._noPoint = false;
        }
        lineTo(x, y) {
            if (this._noPoint)
                this.ctx.moveTo(x, y);
            else
                this.ctx.lineTo(x, y);
            this._cx = x;
            this._cy = y;
            this._noPoint = false;
        }
        relLineTo(dx, dy) {
            this.lineTo(this._cx + dx, this._cy + dy);
        }
        curveTo(x1, y1, x2, y2, x3, y3) {
            if (this._noPoint)
                this.ctx.moveTo(x1, y1);
            this.ctx.bezierCurveTo(x1, y1, x2, y2, x3, y3);
            this._cx = x3;
            this._cy = y3;
            this._noPoint = false;
        }
        _arc(xc, yc, r, a1, a2, neg) {
            r = Math.max(0, r);
            const sx = xc + r * Math.cos(a1), sy = yc + r * Math.sin(a1);
            if (this._noPoint)
                this.ctx.moveTo(sx, sy);
            // Cairo: arc chạy theo chiều tăng góc, góc cuối nhỏ hơn thì cộng 2π cho tới khi lớn hơn
            if (!neg)
                while (a2 < a1)
                    a2 += Math.PI * 2;
            else
                while (a2 > a1)
                    a2 -= Math.PI * 2;
            this.ctx.arc(xc, yc, r, a1, a2, neg);
            this._cx = xc + r * Math.cos(a2);
            this._cy = yc + r * Math.sin(a2);
            this._noPoint = false;
        }
        arc(xc, yc, r, a1, a2) {
            this._arc(xc, yc, r, a1, a2, false);
        }
        arcNegative(xc, yc, r, a1, a2) {
            this._arc(xc, yc, r, a1, a2, true);
        }
        rectangle(x, y, w, h) {
            this.ctx.rect(x, y, w, h);
            this._cx = x;
            this._cy = y;
            this._noPoint = false;
        }
        closePath() {
            this.ctx.closePath();
        }

        // ---- vẽ
        _drawTexts(stroke) {
            for (const t of this._texts)
                t.layout._draw(this.ctx, t.x, t.y, stroke);
        }
        fillPreserve() {
            this.ctx.fill();
            this._drawTexts(false);
        }
        strokePreserve() {
            this.ctx.stroke();
            this._drawTexts(true);
        }
        fill() {
            this.fillPreserve();
            this.newPath();
        }
        stroke() {
            this.strokePreserve();
            this.newPath();
        }
        clip() {
            this.ctx.clip();
            this.newPath();
        }
        paint() {
            const c = this.ctx;
            if (this._op === Operator.CLEAR) {
                c.save();
                c.setTransform(1, 0, 0, 1, 0, 0);
                c.globalCompositeOperation = 'source-over';
                c.clearRect(0, 0, this.canvas.width, this.canvas.height);
                c.restore();
                return;
            }
            if (this._src) {
                c.drawImage(this._src.surface.canvas, this._src.x, this._src.y);
                return;
            }
            c.save();
            c.setTransform(1, 0, 0, 1, 0, 0);
            c.fillRect(0, 0, this.canvas.width, this.canvas.height);
            c.restore();
        }
    }

    return {Context, ImageSurface, LinearGradient, RadialGradient, Operator, LineCap, LineJoin, Format};
})();

// ------------------------------------------------------------------ Pango

const Pango = (() => {
    const SCALE = 1024;

    // Tên font kiểu Pango ("Noto Sans Mono Condensed Medium 12px") -> chuỗi font CSS dùng font nhúng sẵn
    const WEIGHTS = [
        [/\bThin\b/i, 100], [/\bExtra-?Light\b|\bUltra-?Light\b/i, 200], [/\bLight\b/i, 300],
        [/\bMedium\b/i, 500], [/\bSemi-?Bold\b|\bDemi-?Bold\b/i, 600], [/\bExtra-?Bold\b|\bUltra-?Bold\b/i, 800],
        [/\bBold\b/i, 700], [/\bBlack\b|\bHeavy\b/i, 900],
    ];
    function cssFont(spec) {
        const m = spec.trim().match(/^(.*?)[ ,]+([\d.]+)(px)?$/);
        const name = m ? m[1] : spec;
        // Pango không ghi px thì là point, PangoCairo mặc định 96 dpi
        const px = m ? (m[3] ? Number(m[2]) : Number(m[2]) * 96 / 72) : 12;
        let weight = 400;
        for (const [re, w] of WEIGHTS)
            if (re.test(name)) {
                weight = w;
                break;
            }
        let family;
        if (/DejaVu Sans Mono/i.test(name))
            family = '"Menlo", "SF Mono", monospace';
        else if (/Mono/i.test(name))
            family = '"HudMonoCond", "Menlo", monospace';
        else if (/Condensed/i.test(name))
            family = '"HudSansSemiCond", "HudSans", "Helvetica Neue", sans-serif';
        else
            family = '"HudSans", "Helvetica Neue", sans-serif';
        return {css: `${weight} ${px}px ${family}`, px};
    }

    class FontDescription {
        static from_string(spec) {
            const d = new FontDescription();
            Object.assign(d, cssFont(spec));
            return d;
        }
    }

    class AttrList {
        constructor() {
            this.spacing = 0;
        }
        insert(attr) {
            if (attr.type === 'spacing')
                this.spacing = attr.value / SCALE;
        }
    }
    const attr_letter_spacing_new = v => ({type: 'spacing', value: v});

    // Đo chữ dùng chung một canvas ẩn
    const measureCtx = document.createElement('canvas').getContext('2d');

    class Layout {
        constructor() {
            this._font = cssFont('Noto Sans 12px');
            this._spacing = 0;
            this._text = '';
            this._m = null;
        }
        set_font_description(d) {
            this._font = d;
            this._m = null;
        }
        set_attributes(a) {
            this._spacing = a.spacing;
            this._m = null;
        }
        set_text(t) {
            this._text = String(t);
            this._m = null;
        }
        _metrics() {
            if (this._m)
                return this._m;
            const c = measureCtx;
            c.font = this._font.css;
            const chars = this._spacing ? [...this._text] : null;
            const widths = chars ? chars.map(ch => c.measureText(ch).width) : null;
            const tm = c.measureText(this._text || 'Hg');
            const ascent = tm.fontBoundingBoxAscent ?? this._font.px * 0.93;
            const descent = tm.fontBoundingBoxDescent ?? this._font.px * 0.27;
            let w = this._text ? c.measureText(this._text).width : 0;
            if (chars)
                w = widths.reduce((a, b) => a + b, 0) + this._spacing * chars.length;
            this._m = {w, ascent, descent, h: ascent + descent, chars, widths};
            return this._m;
        }
        get_pixel_size() {
            const m = this._metrics();
            return [Math.ceil(m.w), Math.ceil(m.h)];
        }
        get_baseline() {
            return Math.round(this._metrics().ascent * SCALE);
        }
        _draw(ctx, x, y, stroke) {
            const m = this._metrics();
            ctx.save();
            ctx.font = this._font.css;
            ctx.textBaseline = 'alphabetic';
            ctx.textAlign = 'left';
            const by = y + m.ascent;
            const draw = (s, px) => (stroke ? ctx.strokeText(s, px, by) : ctx.fillText(s, px, by));
            if (m.chars) {
                let px = x + this._spacing / 2;
                m.chars.forEach((ch, i) => {
                    draw(ch, px);
                    px += m.widths[i] + this._spacing;
                });
            } else
                draw(this._text, x);
            ctx.restore();
        }
    }

    return {SCALE, FontDescription, AttrList, attr_letter_spacing_new, Layout};
})();

const PangoCairo = {
    create_layout: () => new Pango.Layout(),
    show_layout(cr, layout) {
        layout._draw(cr.ctx, cr._cx, cr._cy, false);
    },
    layout_path(cr, layout) {
        cr._texts.push({layout, x: cr._cx, y: cr._cy});
    },
};
