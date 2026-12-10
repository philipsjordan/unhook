// A link drawn as a Liquid Glass button (GlassButton with asChild), for the glass look.
import { GlassButton } from '../liquid-glass';
import '../../styles/liquid-glass.css';

type Props = { href: string; label: string; icon?: string; material?: 'clear' | 'tinted'; size?: 'sm' | 'md' | 'lg' | 'xl'; className?: string };

export const Svg = ({ path, size = 15 }: { path: string; size?: number }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d={path} /></svg>
);

export default function GlassLink({ href, label, icon, material = 'clear', size = 'sm', className = '' }: Props) {
  return (
    <GlassButton asChild material={material} size={size} tint={material === 'clear' ? 0.35 : undefined} iconPosition="start" icon={icon ? <Svg path={icon} /> : undefined} className={className}>
      <a href={href} className="no-underline">{label}</a>
    </GlassButton>
  );
}
