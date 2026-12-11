// The composer's send button as a Liquid Glass button, for the glass look.
import { GlassButton } from '../liquid-glass';
import '../../styles/liquid-glass.css';

export default function GlassSend() {
  return (
    <GlassButton
      type="submit"
      size="sm"
      material="tinted"
      aria-label="Clean this link"
      className="composer-send-glass bg-white/85 text-black"
      icon={
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          <path d="M12 21V3" />
          <path d="M5 10L12 3L19 10" />
        </svg>
      }
    />
  );
}
