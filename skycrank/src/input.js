// Keyboard, gamepad and touch, merged into one set of buttons.
const KEYS = {
  KeyW: 'up', ArrowUp: 'up', KeyS: 'down', ArrowDown: 'down', KeyA: 'left', ArrowLeft: 'left', KeyD: 'right', ArrowRight: 'right',
  Space: 'jump', ShiftLeft: 'boost', ShiftRight: 'boost', KeyJ: 't1', KeyK: 't2', KeyL: 't3',
};
export class Input {
  constructor({ onAction, touchRoot }) {
    this.held = new Set(); this.fingers = new Map(); this.onAction = onAction; this.enabled = false; this.padPrev = {};
    this.touch = matchMedia('(pointer: coarse)').matches;
    addEventListener('keydown', (e) => {
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      const k = KEYS[e.code];
      if (k && this.enabled) { this.held.add(k); e.preventDefault(); }
      if (e.repeat) return;
      if (e.code === 'Escape') onAction('pause');
      if (e.code === 'KeyR') onAction('reset');
      if (e.code === 'KeyM') onAction('mute');
    });
    addEventListener('keyup', (e) => this.held.delete(KEYS[e.code]));
    addEventListener('blur', () => { this.clear(); onAction('blur'); });
    const mark = () => touchRoot.querySelectorAll('[data-k]').forEach((b) => b.classList.toggle('on', [...this.fingers.values()].includes(b.dataset.k)));
    const under = (e) => document.elementFromPoint(e.clientX, e.clientY)?.closest?.('#touch [data-k]')?.dataset.k;
    touchRoot.addEventListener('pointerdown', (e) => { const k = under(e); if (!k) return; e.preventDefault(); touchRoot.setPointerCapture?.(e.pointerId); this.fingers.set(e.pointerId, k); mark(); });
    touchRoot.addEventListener('pointermove', (e) => { if (!this.fingers.has(e.pointerId)) return; const k = under(e); if (k) this.fingers.set(e.pointerId, k); mark(); });
    for (const t of ['pointerup', 'pointercancel']) addEventListener(t, (e) => { if (this.fingers.delete(e.pointerId)) mark(); });
    touchRoot.addEventListener('contextmenu', (e) => e.preventDefault());
  }
  clear() { this.held.clear(); this.fingers.clear(); }
  read(onGround) {
    const on = new Set([...this.held, ...this.fingers.values()]);
    let pad = null;
    try { pad = [...(navigator.getGamepads?.() || [])].find((p) => p?.connected && p.mapping === 'standard'); } catch { /* blocked in this frame */ }
    if (pad) {
      const [ax, ay] = pad.axes, b = (i) => pad.buttons[i]?.pressed;
      if (ax < -0.4 || b(14)) on.add('left'); if (ax > 0.4 || b(15)) on.add('right');
      if (ay < -0.4 || b(12)) on.add('up'); if (ay > 0.4 || b(13)) on.add('down');
      if (b(0)) on.add('jump'); if (b(5) || b(7)) on.add('boost');
      if (b(2)) on.add('t1'); if (b(3)) on.add('t2'); if (b(1)) on.add('t3');
      if (b(9) && !this.padPrev.start) this.onAction('pause');
      if (b(8) && !this.padPrev.back) this.onAction('reset');
      this.padPrev = { start: b(9), back: b(8) };
    }
    let y = (on.has('up') ? 1 : 0) - (on.has('down') ? 1 : 0);
    if (this.touch && onGround && !y) y = 1; // thumbs are busy enough
    return {
      x: (on.has('right') ? 1 : 0) - (on.has('left') ? 1 : 0), y, jump: on.has('jump'), boost: on.has('boost'),
      trick: on.has('t1') ? 0 : on.has('t2') ? 1 : on.has('t3') ? 2 : -1,
    };
  }
}
