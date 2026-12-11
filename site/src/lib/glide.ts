// systm's glide (useGlide), for menus: one grey highlight slides between the items under the pointer or the
// keyboard focus, instead of each item lighting up on its own. Used by the nav's Platforms menu and the chat's
// "Install with" menu. The container needs position: relative (or absolute); the highlight is .glide.

export function glide(container: HTMLElement, items: string) {
  const g = document.createElement('span');
  g.className = 'glide';
  g.setAttribute('aria-hidden', 'true');
  container.prepend(g);
  container.dataset.glide = '';
  let shown = false;

  const place = (target: HTMLElement | null) => {
    if (!target) {
      g.style.opacity = '0';
      shown = false;
      return;
    }
    const c = container.getBoundingClientRect();
    const r = target.getBoundingClientRect();
    // the container may be scaled while it animates in: measure in its own pixels
    const sx = container.offsetWidth ? c.width / container.offsetWidth : 1;
    const sy = container.offsetHeight ? c.height / container.offsetHeight : 1;
    const x = (r.left - c.left) / sx - container.clientLeft;
    const y = (r.top - c.top) / sy - container.clientTop;
    const set = () => {
      g.style.transform = `translate(${x}px, ${y}px)`;
      g.style.width = `${r.width / sx}px`;
      g.style.height = `${r.height / sy}px`;
    };
    if (!shown) {
      // first item: appear in place, no slide in from the corner
      g.style.transition = 'none';
      set();
      void g.offsetWidth;
      g.style.transition = '';
      g.style.opacity = '1';
      shown = true;
      return;
    }
    set();
  };

  container.addEventListener('pointerover', (e) => {
    if (e.pointerType === 'touch') return;
    place((e.target as Element).closest<HTMLElement>(items));
  });
  container.addEventListener('pointerleave', () => place(container.querySelector<HTMLElement>(`${items}:focus-visible`)));
  container.addEventListener('focusin', (e) => place((e.target as Element).closest<HTMLElement>(items)));
  container.addEventListener('focusout', (e) => {
    if (!container.contains(e.relatedTarget as Node)) place(null);
  });
  return { reset: () => place(null) };
}
