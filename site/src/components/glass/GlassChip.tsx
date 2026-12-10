// An example chip ("X", "YouTube"…) as a small Liquid Glass button, for the glass look.
// The page's script finds it by the dx-chip class and its data-url (it listens on the document).
import { GlassButton } from '../liquid-glass';
import { Svg } from './GlassLink';
import '../../styles/liquid-glass.css';

export default function GlassChip({ url, label, icon }: { url: string; label: string; icon?: string }) {
  return (
    <GlassButton size="sm" material="tinted" iconPosition="start" icon={icon ? <Svg path={icon} size={13} /> : undefined} className="dx-chip bg-white/12 text-white" data-url={url}>
      {label}
    </GlassButton>
  );
}
