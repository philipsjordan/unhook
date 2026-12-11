// Liquid Glass buttons for the chat's replies on the glass look. The replies are built by the page's script, not
// by Astro, so these are mounted straight into the DOM with React (loaded only on /glass). Returns the element to
// insert, and a way to change the label (Copy link → Copied). Click and key listeners go on the returned element:
// events from the button inside bubble up to it.
import { createRoot } from 'react-dom/client';
import { GlassButton } from '../liquid-glass';
import '../../styles/liquid-glass.css';

export interface GlassOptions {
  label?: string;
  /** An icon element from the page (Moji or a brand mark), copied in as markup. */
  icon?: Element;
  href?: string;
  newTab?: boolean;
  /** Primary: the bright, near-white glass (systm's inverse). Otherwise the dark tinted glass. */
  primary?: boolean;
  ariaLabel?: string;
}

export function glassButton(o: GlassOptions) {
  const host = document.createElement('span');
  host.className = 'glass-host';
  const root = createRoot(host);
  const render = (label = o.label) => {
    const icon = o.icon ? <span className="glass-icon" aria-hidden="true" dangerouslySetInnerHTML={{ __html: o.icon.outerHTML }} /> : undefined;
    const props = { size: 'sm' as const, material: 'tinted' as const, icon, iconPosition: 'start' as const, className: o.primary ? 'bg-white/85 text-black' : 'bg-white/12 text-white' };
    root.render(
      o.href ? (
        <GlassButton asChild {...props}>
          <a href={o.href} className="no-underline" aria-label={o.ariaLabel} {...(o.newTab ? { target: '_blank', rel: 'noopener noreferrer' } : {})}>
            {label}
          </a>
        </GlassButton>
      ) : (
        <GlassButton type="button" aria-label={o.ariaLabel} {...props}>
          {label}
        </GlassButton>
      ),
    );
  };
  render();
  return { el: host, setLabel: (label: string) => render(label) };
}
