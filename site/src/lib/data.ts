// The app's own rule files, shared as-is: the site never keeps a copy of its own.
import rulesJSON from '../../../Sources/UnhookCore/Resources/rules.json';
import trackersJSON from '../../../Sources/UnhookCore/Resources/trackers.json';
import { Cleaner, type Rules } from './cleaner.ts';
import type { Trackers } from './explain.ts';

export const rules = rulesJSON as unknown as Rules;
export const trackers = trackersJSON as unknown as Trackers;
export const cleaner = new Cleaner(rules);

/** Made-up links for the "Or try one" chips: fake handles and IDs, never real posts or people. */
export const examples: { id: string; label: string; icon?: string; url: string }[] = [
  { id: 'x', label: 'X', icon: 'x', url: 'https://x.com/unhook_demo/status/1866000000000000001?s=46&t=dW5ob29rLWRlbW8tdG9rZW4' },
  { id: 'youtube', label: 'YouTube', icon: 'youtube', url: 'https://www.youtube.com/watch?v=aBcDeFgHiJk&si=Xy12AbCdEfGh3iJk&feature=shared&t=42' },
  { id: 'instagram', label: 'Instagram', icon: 'instagram', url: 'https://www.instagram.com/reel/DEm0Re3lUnh/?igsh=MWQ1ZGUxMzBkMA%3D%3D&utm_source=ig_web_copy_link' },
  { id: 'tiktok', label: 'TikTok', icon: 'tiktok', url: 'https://www.tiktok.com/@unhook.demo/video/7400000000000000001?is_from_webapp=1&sender_device=pc&web_id=7390000000000000002&_t=8pUnhookDemo&_r=1' },
  { id: 'spotify', label: 'Spotify', icon: 'spotify', url: 'https://open.spotify.com/track/0UnhookDemoTrack00000a?si=4f1e2d3c4b5a6978&context=spotify%3Aplaylist%3A0UnhookDemoPlaylist000' },
  { id: 'linkedin', label: 'LinkedIn', url: 'https://www.linkedin.com/posts/unhook-demo_privacy-activity-7270000000000000003-AbCd?utm_source=share&utm_medium=member_ios&rcm=ACoAAUnhookDemoMember' },
  { id: 'amazon', label: 'Amazon', url: 'https://www.amazon.com/Demo-Ceramic-Coffee-Mug-White/dp/B0DEMO1234/ref=sr_1_3?crid=2DEMO7QX&keywords=coffee+mug&qid=1733000000&sprefix=coffee+m%2Caps%2C180&sr=8-3' },
  { id: 'outlook', label: 'Outlook link', url: 'https://eur02.safelinks.protection.outlook.com/?url=https%3A%2F%2Fshop.example.com%2Fsale%3Futm_source%3Dnewsletter%26utm_medium%3Demail%26mc_eid%3Dd3m0e1d42&data=05%7C02%7Cyou%40example.com%7C&sdata=demo&reserved=0' },
  { id: 'figma', label: 'Figma', icon: 'figma', url: 'https://www.figma.com/design/UnhookDemoFile1/Unhook-Demo?node-id=12-345&t=UnhookDemoShare-1&fuid=1234567890' },
];
