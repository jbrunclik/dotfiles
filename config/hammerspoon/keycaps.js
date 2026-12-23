// Centres what's drawn in each element, not its line of text: CSS centres the
// line, where a comma sits at the bottom and a backtick at the top. Letters,
// digits and words are centred by capital height, so they share a baseline and
// a Q's or p's tail hangs below; any other mark by its own ink. Loaded by the
// panels' pages; called after each render with the elements, one text in each.
const keycapContext = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
const keycapInk = new Map();

// Where a text's ink is, in px from its start and its baseline (up is
// negative). Read off its pixels: WebKit's measureText never reports ink as
// ending above the baseline, so it takes a backtick to be as tall as a letter.
function inkOf(text, font) {
  const key = font + '\n' + text;
  if (keycapInk.has(key)) return keycapInk.get(key);
  const c = keycapContext, scale = 4, pad = 8;
  c.font = font;
  const width = c.measureText(text).width, size = parseFloat(font.match(/([\d.]+)px/)[1]);
  const w = Math.ceil((width + 2 * pad) * scale), h = Math.ceil(size * 2.5 * scale), base = size * 1.5;
  c.canvas.width = w; c.canvas.height = h;  // clears it, and its font
  c.scale(scale, scale); c.font = font; c.fillText(text, pad, base);
  const { data } = c.getImageData(0, 0, w, h);
  let left = w, right = -1, top = h, bottom = -1;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    if (data[(y * w + x) * 4 + 3] < 128) continue;
    left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
  }
  const ink = right < 0 ? { x: width / 2, y: 0, width }
    : { x: (left + right + 1) / 2 / scale - pad, y: (top + bottom + 1) / 2 / scale - base, width };
  keycapInk.set(key, ink);
  return ink;
}

function centerCaps(elements) {
  // Written, then measured, then moved: one layout for all of them
  const caps = [...elements].filter((el) => el.textContent.trim()).map((el) => {
    const text = el.textContent, span = document.createElement('span'), probe = document.createElement('i');
    span.style.cssText = 'display: inline-block; padding: 0; margin: 0; border: 0';
    probe.style.cssText = 'display: inline-block; width: 0; height: 0; margin: 0';  // sits on the baseline
    span.append(text, probe);
    el.replaceChildren(span);
    return { el, text, span, probe };
  });
  const moves = caps.map(({ el, text, span, probe }) => {
    const font = getComputedStyle(el).font, ink = inkOf(text, font);
    const y = /[A-Z0-9]/.test(text) ? inkOf('H', font).y : ink.y;
    const box = el.getBoundingClientRect(), start = span.getBoundingClientRect().left;
    // WebKit rounds a baseline up to a whole pixel: aimed half a pixel above
    // the wanted one, it lands there; aimed right at it, often one too low
    const snap = (v) => (Math.round(v * devicePixelRatio) - 0.5) / devicePixelRatio;
    return [box.left + box.width / 2 - start - ink.x,
            snap(box.top + box.height / 2 - y) - probe.getBoundingClientRect().bottom];
  });
  caps.forEach(({ span, probe }, i) => {
    probe.remove();
    span.style.transform = `translate(${moves[i][0]}px, ${moves[i][1]}px)`;
  });
}
