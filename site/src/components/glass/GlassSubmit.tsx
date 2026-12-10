// The paste bar's Clean button as a Liquid Glass button, for the glass look.
import { GlassButton } from '../liquid-glass';
import '../../styles/liquid-glass.css';

export default function GlassSubmit({ label }: { label: string }) {
  return <GlassButton type="submit" size="md" material="tinted" className="bg-[oklch(0.62_0.21_25)] text-white">{label}</GlassButton>;
}
