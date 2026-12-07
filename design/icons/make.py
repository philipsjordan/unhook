#!/usr/bin/env python3
"""Writes the icon concept SVGs and preview.html from one place.

Each concept is a glyph drawn on an 18x18 grid (the menu bar size, in points). The menu bar version is that glyph
in black, as a template image (macOS tints it). The app icon puts the same glyph, scaled up and coloured, on a
macOS-style squircle. Run: python3 design/icons/make.py
"""
import pathlib

HERE = pathlib.Path(__file__).parent
INK = "#000"  # template colour; the preview swaps it for currentColor

# ---- glyphs (18x18). {ink} is the glyph colour, {a1}/{a2} accents (= ink in the menu bar version) ----

UNDERCOVER = """
  <path d="M4.2 7.4 V6.6 A4.8 4.4 0 0 1 13.8 6.6 V7.4 Z" fill="{a1}"/>
  <circle cx="9" cy="1.9" r="1.15" fill="{a1}"/>
  <rect x="3.2" y="6.9" width="11.6" height="2.1" rx="0.8" fill="{a2}"/>
  <rect x="2.3" y="10.6" width="5.9" height="4.2" rx="1.7" fill="{ink}"/>
  <rect x="9.8" y="10.6" width="5.9" height="4.2" rx="1.7" fill="{ink}"/>
  <path d="M8.1 12.1 Q9 11.2 9.9 12.1" fill="none" stroke="{ink}" stroke-width="1.2" stroke-linecap="round"/>
"""

HOOK_PATH = "M11.2 4.4 V11.2 A3.2 3.2 0 0 1 4.8 11.2 V8.6 M4.8 8.6 L6.5 10.2"
HOOK_SLASH = """
  <defs><mask id="{id}-cut" maskUnits="userSpaceOnUse" x="0" y="0" width="18" height="18">
    <rect width="18" height="18" fill="#fff"/>
    <path d="M2.6 2.6 L15.4 15.4" stroke="#000" stroke-width="3.8" stroke-linecap="round"/>
  </mask></defs>
  <g mask="url(#{id}-cut)" fill="none" stroke="{ink}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="11.2" cy="2.9" r="1.45"/>
    <path d="%s"/>
  </g>
  <path d="M2.6 2.6 L15.4 15.4" stroke="{a1}" stroke-width="1.6" stroke-linecap="round"/>
""" % HOOK_PATH

LINK_UNHOOKED = """
  <g fill="none" stroke="{ink}" stroke-width="1.6" stroke-linecap="round">
    <g transform="rotate(-45 7 7)">
      <rect x="0.4" y="4.9" width="7.6" height="4.2" rx="2.1"/>
      <rect x="5.4" y="4.9" width="7.6" height="4.2" rx="2.1"/>
    </g>
  </g>
  <g fill="none" stroke="{a1}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" transform="rotate(25 14 13)">
    <circle cx="14.4" cy="9.6" r="1.05"/>
    <path d="M14.4 10.65 V14.6 A1.9 1.9 0 0 1 10.6 14.6 V13.4"/>
  </g>
"""

U_HOOK = """
  <g fill="none" stroke="{ink}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="5" cy="2.7" r="1.45"/>
    <path d="M5 4.2 V10.6 A4 4 0 0 0 13 10.6 V6.2"/>
  </g>
  <circle cx="13" cy="5.4" r="1.15" fill="{a1}"/>
"""

# The link from the user's icon set (Figma: ICN-Clone, "link / smooth (2px, r2.5)"), 24x24 grid, 2px stroke.
# Its bottom-right corner is empty, so each variant puts a small badge there.
MOJI_LINK = (
    '<path d="M17.8337 13.591L18.7176 12.7071C19.6982 11.7217 20.248 10.3876 20.2464 8.99739C20.2447 7.60718 '
    '19.6917 6.27438 18.7087 5.29135C17.7257 4.30832 16.3929 3.75533 15.0027 3.75367C13.6124 3.752 12.2783 4.30181 '
    '11.293 5.28249L10.4091 6.16639"/>'
    '<path d="M6.16639 10.4091L5.28249 11.293C4.30181 12.2783 3.752 13.6124 3.75367 15.0027C3.75533 16.3929 4.30832 '
    '17.7257 5.29135 18.7087C6.27438 19.6917 7.60718 20.2447 8.99739 20.2464C10.3876 20.248 11.7217 19.6982 '
    '12.7071 18.7176L13.591 17.8337"/>'
    '<path d="M9.52515 14.4749L14.4749 9.52515"/>'
)


def moji(badge, cut=0, badge_mask=None):
    """The link, a badge in its empty corner around (19.5, 19.5), and with `cut` a knockout ring that stays clear
    of the link's own strokes (their ends are about 5.1 from that point)."""
    defs = ""
    link_mask = ""
    if cut:
        defs += ('<mask id="{id}-k" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24">'
                 f'<rect width="24" height="24" fill="#fff"/><circle cx="19.5" cy="19.5" r="{cut}" fill="#000"/></mask>')
        link_mask = ' mask="url(#{id}-k)"'
    if badge_mask:
        defs += ('<mask id="{id}-b" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24">'
                 '<rect width="24" height="24" fill="#fff"/>' + badge_mask + '</mask>')
    return f"""
  <defs>{defs}</defs>
  <g{link_mask} fill="none" stroke="{{ink}}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">{MOJI_LINK}</g>
  {badge}
"""


X_LINES = "M17.7 17.7L21.3 21.3M21.3 17.7L17.7 21.3"
HOOK = "M21 17.5 V20 C21 22.3 17.6 22.3 17.6 20 V19.1"
SMALL_HOOK = "M20.5 18.4 V20.1 C20.5 21.7 18.2 21.7 18.2 20.1 V19.5"

LINK_X = moji(f'<path d="{X_LINES}" stroke="{{a1}}" stroke-width="2" stroke-linecap="round"/>')
LINK_X_DOT = moji('<circle cx="19.5" cy="19.5" r="4" fill="{a1}" mask="url(#{id}-b)"/>', cut=4.9,
                  badge_mask='<path d="M18.1 18.1L20.9 20.9M20.9 18.1L18.1 20.9" stroke="#000" stroke-width="1.5" stroke-linecap="round"/>')
LINK_HOOK = moji(f'<g fill="none" stroke="{{a1}}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">'
                 f'<circle cx="21" cy="16.2" r="1.3"/><path d="{HOOK}"/></g>')
LINK_HOOK_DOT = moji('<circle cx="19.5" cy="19.5" r="4" fill="{a1}" mask="url(#{id}-b)"/>', cut=4.9,
                     badge_mask=('<g fill="none" stroke="#000" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round">'
                                 f'<circle cx="20.5" cy="17.6" r="0.8"/><path d="{SMALL_HOOK}"/></g>'))

MOJI_BG = ("#343A55", "#161A2A")

CONCEPTS = [
    dict(id="undercover", name="Undercover",
         note="Your idea: a knit beanie and dark shades, the link going incognito. Kept away from Chrome's Incognito "
              "mark (a fedora over round, open glasses): soft beanie with a pom, solid rectangular lenses.",
         glyph=UNDERCOVER, bg=("#FFD45C", "#FFA928"), ink="#1E2640", a1="#1E2640", a2="#E9503F"),
    dict(id="hook-slash", name="No hooks",
         note="A fish hook, struck through, in the same idiom as macOS's own bell.slash or eye.slash. "
              "Reads instantly as ‘no hooks’; the plainest of the four.",
         glyph=HOOK_SLASH, bg=("#4C9BFF", "#1D5FE0"), ink="#fff", a1="#fff", a2="#fff"),
    dict(id="link-unhooked", name="Link, unhooked",
         note="The chain link you already know from the menu bar, with the hook dropping off it. "
              "Says what the app does; the hook gets small at 16px.",
         glyph=LINK_UNHOOKED, bg=("#3FD28A", "#139A5B"), ink="#fff", a1="#0B4D2E", a2="#fff"),
    dict(id="u-hook", name="U-hook",
         note="A U drawn as a hook, eye at the top, with the barb filed off to a round tip: harmless now. "
              "A monogram for the name; works if the name stays.",
         glyph=U_HOOK, bg=("#8C6BFF", "#4A2BD4"), ink="#fff", a1="#FFD45C", a2="#fff"),
    dict(id="moji-x", name="Link + close", grid=24,
         note="Your link icon with a \u00d7 in its empty corner: the tracking part, removed. Familiar from macOS's own "
              "badged symbols (link.badge.plus). Clear at 16px.",
         glyph=LINK_X, bg=MOJI_BG, ink="#fff", a1="#FF5A4E", a2="#fff"),
    dict(id="moji-x-dot", name="Link + close dot", grid=24,
         note="The same, with the \u00d7 knocked out of a solid dot. Heavier, reads as a badge even at 16px; in the app "
              "icon the dot carries the colour.",
         glyph=LINK_X_DOT, bg=MOJI_BG, ink="#fff", a1="#FF5A4E", a2="#fff"),
    dict(id="moji-hook", name="Link + hook", grid=24,
         note="Your link with a small fish hook in the corner: the hook that came off it. Ties to the name; the hook is "
              "about 6px tall in the menu bar, so it reads as a squiggle at 16px.",
         glyph=LINK_HOOK, bg=MOJI_BG, ink="#fff", a1="#FF9F2E", a2="#fff"),
    dict(id="moji-hook-dot", name="Link + hook dot", grid=24,
         note="The hook knocked out of a solid dot, so the corner holds up at small sizes even if the hook itself gets "
              "tiny.",
         glyph=LINK_HOOK_DOT, bg=MOJI_BG, ink="#fff", a1="#FF9F2E", a2="#fff"),
]


def glyph(c, ink=None, a1=None, a2=None, uid=None):
    g = c["glyph"].replace("{id}", uid or c["id"])
    return g.replace("{ink}", ink or c["ink"]).replace("{a1}", a1 or c["a1"]).replace("{a2}", a2 or c["a2"])


def menubar_svg(c, colour=INK, uid=None, size=18):
    body = glyph(c, colour, colour, colour, uid)
    g = c.get("grid", 18)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {g} {g}">{body}</svg>'


def app_svg(c, uid=None, size=1024):
    u = uid or c["id"]
    top, bottom = c["bg"]
    g = c.get("grid", 18)
    s = 540 / g  # the glyph's grid fills 540 of the 824 squircle
    off = 512 - g / 2 * s
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="{u}-bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>
    <linearGradient id="{u}-sheen" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".28"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient>
    <filter id="{u}-shadow" x="-10%" y="-10%" width="120%" height="125%"><feDropShadow dx="0" dy="12" stdDeviation="14" flood-opacity=".28"/></filter>
  </defs>
  <g filter="url(#{u}-shadow)"><rect x="100" y="100" width="824" height="824" rx="185" fill="url(#{u}-bg)"/></g>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#{u}-sheen)"/>
  <g transform="translate({off} {off}) scale({s})">{glyph(c, uid=u + "-app")}</g>
</svg>'''


def preview():
    rows = []
    for c in CONCEPTS:
        bars = []
        for theme in ("light", "dark"):
            sizes = "".join(
                '<figure>%s<figcaption>%d</figcaption></figure>'
                % (menubar_svg(c, "currentColor", "%s-%s-%d" % (c["id"], theme, px), px), px)
                for px in (16, 18, 32))
            bars.append(f'<div class="bar {theme}"><span class="clock">Mon 7 Dec</span>{sizes}</div>')
        rows.append(f'''
<section>
  <header><h2>{c["name"]}</h2><p>{c["note"]}</p><code>{c["id"]}-menubar.svg · {c["id"]}-app.svg</code></header>
  <div class="bars">{"".join(bars)}</div>
  <div class="apps">
    <figure>{app_svg(c, f"{c['id']}-128", 128)}<figcaption>128</figcaption></figure>
    <figure>{app_svg(c, f"{c['id']}-512", 512)}<figcaption>512</figcaption></figure>
  </div>
</section>''')
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Unhook icon concepts</title>
<style>
  body {{ font: 14px/1.45 -apple-system, BlinkMacSystemFont, sans-serif; margin: 40px; color: #1d1d1f; background: #f5f5f7; }}
  h1 {{ font-size: 28px; margin: 0 0 4px; }} h2 {{ font-size: 20px; margin: 0 0 4px; }}
  .lead {{ color: #6e6e73; margin: 0 0 32px; max-width: 760px; }}
  section {{ background: #fff; border-radius: 18px; padding: 28px; margin-bottom: 28px; display: grid;
            grid-template-columns: 320px 1fr; gap: 12px 40px; align-items: start; }}
  header p {{ color: #424245; margin: 0 0 8px; }} code {{ color: #86868b; font-size: 12px; }}
  .bars {{ display: flex; flex-direction: column; gap: 10px; }}
  .bar {{ display: flex; align-items: center; gap: 22px; height: 52px; padding: 0 18px; border-radius: 10px; }}
  .bar.light {{ background: linear-gradient(#e9e9ee, #dcdce2); color: #000; }}
  .bar.dark {{ background: linear-gradient(#26262b, #1a1a1e); color: #fff; }}
  .clock {{ font-size: 13px; opacity: .85; order: 9; margin-left: auto; }}
  .bar figure {{ display: flex; align-items: center; gap: 6px; margin: 0; }}
  .bar figcaption {{ font-size: 11px; opacity: .5; }}
  .apps {{ grid-column: 1 / -1; display: flex; align-items: flex-end; gap: 32px; }}
  .apps figure {{ margin: 0; text-align: center; }} .apps figcaption {{ color: #86868b; font-size: 12px; }}
  svg {{ display: block; }}
</style></head><body>
<h1>Unhook icon concepts</h1>
<p class="lead">Drafts to pick from, nothing is wired into the app yet. Each concept is one glyph on an 18&times;18pt grid:
in black as the menu bar template icon (macOS tints it, shown here on light and dark bars at 16, 18 and 32px),
and coloured on a squircle as the app icon (128 and 512px).</p>
{"".join(rows)}
</body></html>'''


for c in CONCEPTS:
    (HERE / f"{c['id']}-menubar.svg").write_text(menubar_svg(c) + "\n")
    (HERE / f"{c['id']}-app.svg").write_text(app_svg(c) + "\n")
(HERE / "preview.html").write_text(preview())
print("wrote", len(CONCEPTS) * 2, "SVGs and preview.html")
