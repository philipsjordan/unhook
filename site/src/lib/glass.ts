// Liquid glass: elements marked data-glass bend what's behind them at their edges, like a lens, instead of only
// blurring it. Each one gets its own SVG filter, sized to it: a displacement map that is neutral in the middle and
// pushes pixels outwards towards the rounded edges, used as the element's backdrop-filter.
// Only Chromium can use an SVG filter as a backdrop-filter; everywhere else (and with reduced transparency) the
// elements keep their plain frosted blur from CSS. No images or requests: the map is an inline data URI.

const NS = 'http://www.w3.org/2000/svg';

function isChromium() {
  const brands = (navigator as Navigator & { userAgentData?: { brands: { brand: string }[] } }).userAgentData?.brands;
  return !!brands?.some((b) => /Chromium/.test(b.brand));
}

/** The displacement map: red = sideways push, green = up/down push, 50% grey = no push. */
function map(w: number, h: number, r: number, edge: number) {
  const inner = `<rect x="${edge}" y="${edge}" width="${Math.max(0, w - 2 * edge)}" height="${Math.max(0, h - 2 * edge)}" rx="${Math.max(0, r - edge)}" fill="rgb(128,128,0)" style="filter:blur(${edge / 2.2}px)"/>`;
  const svg =
    `<svg xmlns="${NS}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">` +
    `<defs><linearGradient id="x" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#000"/><stop offset="1" stop-color="#f00"/></linearGradient>` +
    `<linearGradient id="y" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#000"/><stop offset="1" stop-color="#0f0"/></linearGradient></defs>` +
    `<rect width="${w}" height="${h}" fill="#000"/>` +
    `<rect width="${w}" height="${h}" rx="${r}" fill="url(#x)"/>` +
    `<rect width="${w}" height="${h}" rx="${r}" fill="url(#y)" style="mix-blend-mode:screen"/>` +
    inner +
    `</svg>`;
  return `data:image/svg+xml,${encodeURIComponent(svg)}`;
}

export function initGlass() {
  if (!isChromium()) return;
  if (matchMedia('(prefers-reduced-transparency: reduce)').matches) return;
  const elements = [...document.querySelectorAll<HTMLElement>('[data-glass]')];
  if (!elements.length) return;

  const defs = document.createElementNS(NS, 'svg');
  defs.setAttribute('width', '0');
  defs.setAttribute('height', '0');
  defs.setAttribute('aria-hidden', 'true');
  defs.style.position = 'absolute';
  document.body.append(defs);
  document.documentElement.classList.add('glass');

  elements.forEach((el, i) => {
    const id = `glass-${i}`;
    const filter = document.createElementNS(NS, 'filter');
    filter.setAttribute('id', id);
    filter.setAttribute('color-interpolation-filters', 'sRGB');
    filter.setAttribute('filterUnits', 'userSpaceOnUse');
    filter.setAttribute('primitiveUnits', 'userSpaceOnUse');
    const image = document.createElementNS(NS, 'feImage');
    image.setAttribute('result', 'map');
    image.setAttribute('preserveAspectRatio', 'none');
    const blur = document.createElementNS(NS, 'feGaussianBlur');
    blur.setAttribute('in', 'SourceGraphic');
    blur.setAttribute('result', 'soft');
    const move = document.createElementNS(NS, 'feDisplacementMap');
    move.setAttribute('in', 'soft');
    move.setAttribute('in2', 'map');
    move.setAttribute('xChannelSelector', 'R');
    move.setAttribute('yChannelSelector', 'G');
    filter.append(image, blur, move);
    defs.append(filter);

    const strength = Number(el.dataset.glass || 1);
    const update = () => {
      const { width: w, height: h } = el.getBoundingClientRect();
      if (!w || !h) return;
      const r = Math.min(parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0, h / 2);
      const edge = Math.min(h * 0.26, 18);
      for (const node of [filter, image]) {
        node.setAttribute('x', '0');
        node.setAttribute('y', '0');
        node.setAttribute('width', String(w));
        node.setAttribute('height', String(h));
      }
      image.setAttribute('href', map(Math.round(w), Math.round(h), r, edge));
      blur.setAttribute('stdDeviation', String(el.dataset.glassBlur ?? 0.4));
      move.setAttribute('scale', String(Math.round(Math.min(h, 60) * 0.9 * strength)));
      el.style.backdropFilter = `url(#${id}) saturate(1.6) brightness(1.08)`;
    };
    update();
    new ResizeObserver(update).observe(el);
  });
}
