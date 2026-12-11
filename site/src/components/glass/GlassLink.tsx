// A link drawn as a Liquid Glass button (GlassButton with asChild), for the glass look.
import { GlassButton } from '../liquid-glass';
import '../../styles/liquid-glass.css';

// strokeIcon: a Moji icon (its elements, as in lib/icons.ts), drawn as a stroke icon
type Moji = [string, Record<string, string>][];
type Props = { href: string; label: string; icon?: string; strokeIcon?: Moji; material?: 'clear' | 'tinted'; size?: 'sm' | 'md' | 'lg' | 'xl'; className?: string };
const StrokeSvg = ({ nodes, size = 15 }: { nodes: Moji; size?: number }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
    {nodes.map(([tag, attrs], i) => (tag === 'circle' ? <circle key={i} {...attrs} /> : <path key={i} {...attrs} />))}
  </svg>
);

// "w h" or "w h x y" (a logo whose drawing doesn't start at 0 0)
const boxOf = (s: string) => { const [w, h, x = '0', y = '0'] = s.split(' '); return `${x} ${y} ${w} ${h}`; };
// a logo path, or "@<width> <height>|<d>" for logos on another canvas (see platforms.ts)
export const Svg = ({ path, size = 15 }: { path: string; size?: number }) => {
  const [box, d] = path.startsWith('@') ? [boxOf(path.slice(1, path.indexOf('|'))), path.slice(path.indexOf('|') + 1)] : ['0 0 24 24', path];
  return <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox={box} fill="currentColor" aria-hidden="true"><path d={d} /></svg>;
};

export default function GlassLink({ href, label, icon, strokeIcon, material = 'clear', size = 'sm', className = '' }: Props) {
  return (
    <GlassButton asChild material={material} size={size} tint={material === 'clear' ? 0.35 : undefined} iconPosition="start" icon={strokeIcon ? <StrokeSvg nodes={strokeIcon} /> : icon ? <Svg path={icon} /> : undefined} className={className}>
      <a href={href} className="no-underline">{label}</a>
    </GlassButton>
  );
}
