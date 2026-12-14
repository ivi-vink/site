"""finch-v.svg, swooping in from the top left along a golden spiral.

Golden choices: canvas width : height = phi, bird sizes leader : rank1 : rank2 = sqrt(phi) : phi^(1/4) : 1,
V depth : V half-width = phi^1.5 : 1 (half-angle ~26 deg), spiral grows by phi per quarter turn.
The canvas is cropped tight to the flock and wind arc, so the swoop trail is cut where it enters on the left.
Run: mise run birds   (writes static/birds/finch-v-golden.svg; fails if a layout check fails)
Args (optional): SIGMA (spiral winding, 1), R (spiral radius at the hand-off, 15).
"""
import math, sys
PHI = (1 + 5**.5) / 2
MARGIN = 1.5                       # crop margin around the drawing
S_LEAD = .5
S1, S2 = S_LEAD / PHI**.25, S_LEAD / PHI**.5   # gentle size steps keep the back birds legible
DEPTH = 14.4                       # rank-to-rank distance along the heading
SIDE = DEPTH / PHI**1.5            # V half-width per rank -> half-angle atan(phi^-1.5) ~ 25.9 deg
STROKE = .7                        # same visual outline weight on every bird

# golden spiral r = R * phi^(t / (pi/2)). The flock flies inward (t decreasing), so the trail behind it
# widens and leaves the canvas, and the path tightens into the pull-up: a swoop.
B = math.log(PHI) / (math.pi / 2)
HEAD_DEG = -12                     # leader climbs slightly out of the swoop (screen y is down)
R = float(sys.argv[2]) if len(sys.argv) > 2 else 15.0                           # radius of curvature scale where the trail hands over to the V
SIGMA = int(sys.argv[1]) if len(sys.argv) > 1 else 1
ang = lambda v: math.degrees(math.atan2(v[1], v[0]))
def raw(t): r = R * math.exp(B * t); return r * math.cos(SIGMA * t), r * math.sin(SIGMA * t)
def raw_head(t, e=1e-4):           # flight direction = decreasing t
    (x0, y0), (x1, y1) = raw(t + e), raw(t - e); n = math.hypot(x1 - x0, y1 - y0); return (x1 - x0) / n, (y1 - y0) / n
RHO = math.radians(HEAD_DEG - ang(raw_head(0)))
def spiral(t):
    x, y = raw(t); return x * math.cos(RHO) - y * math.sin(RHO), x * math.sin(RHO) + y * math.cos(RHO)
t_end = 0.0
T = (math.cos(math.radians(HEAD_DEG)), math.sin(math.radians(HEAD_DEG))); Nn = (-T[1], T[0])

# rigid V in the frame of the heading; the trail feeds into the tail of the V
E = spiral(t_end)
tail = (E[0] + T[0] * 2, E[1] + T[1] * 2)
def at(back, side):
    d = 2 * DEPTH - back
    return tail[0] + T[0] * d + Nn[0] * side, tail[1] + T[1] * d + Nn[1] * side
birds = [(*at(0, 0), S_LEAD)] + [(*at(DEPTH * r, s * SIDE * r), sc) for r, sc in ((1, S1), (2, S2)) for s in (-1, 1)]

rot = math.degrees(math.atan2(T[0], -T[1]))       # art faces up
_c, _s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
def art(x, y, s, ax, ay):          # bird art coords -> canvas
    px, py = (ax - 16) * s, (ay - 16) * s
    return x + px * _c - py * _s, y + px * _s + py * _c
OUTLINE = [(1, 13), (31, 13), (8, 10), (24, 10), (16, 3), (12, 29), (20, 29), (5, 18), (27, 18)]
WIND = [(-6.5, 12.5), (16, -3.75), (38.5, 12.5), (3.5, 3), (28.5, 3)]
def drawn(bs):                     # every point that must stay on canvas
    return [art(*b, *p) for b in bs for p in OUTLINE] + [art(*bs[0], *p) for p in WIND]

# crop: height hugs the drawing, width = phi * height, drawing pushed to the right edge
xs, ys = zip(*drawn(birds))
H = max(ys) - min(ys) + 2 * MARGIN
W = H * PHI
dx, dy = W - MARGIN - max(xs), MARGIN - min(ys)
birds = [(x + dx, y + dy, s) for x, y, s in birds]
import itertools
trail = ((x + dx, y + dy) for x, y in (spiral(t_end + i * .01) for i in range(0, 2000)))
trail = list(itertools.takewhile(lambda p: -4 < p[0] < W + 4 and -4 < p[1] < H + 4, trail))

# ---- checks ----
def check():
    assert abs(W / H - PHI) < 1e-9
    assert abs(S_LEAD / S2 - PHI**.5) < 1e-9 and abs(DEPTH / SIDE - PHI**1.5) < 1e-9
    for i, (x1, y1, s1) in enumerate(birds):           # wing half-span 15 art units
        for x2, y2, s2 in birds[i + 1:]:
            gap = math.hypot(x2 - x1, y2 - y1) - 15 * (s1 + s2)
            assert gap > .5, f"birds overlap/touch: gap {gap:.2f}"
    for X, Y in drawn(birds):
        assert MARGIN - 1e-6 <= X <= W - MARGIN + 1e-6 and MARGIN - 1e-6 <= Y <= H - MARGIN + 1e-6, f"off canvas at {X:.1f},{Y:.1f}"
    sx, sy = trail[-1]                                  # trail is cut entering from the left or top-left
    assert sx < 0 or (sy < 0 and sx < W / PHI), f"trail starts at {sx:.1f},{sy:.1f}"
    ex, ey = trail[0]                                   # and ends clear of the rear birds
    assert all(math.hypot(ex - x, ey - y) > 15 * s for x, y, s in birds[3:])
    assert len(trail) > 50, "trail barely visible"
check()

def bird(x, y, s, extra=""):
    return (f'  <g transform="translate({x:.2f} {y:.2f}) rotate({rot:.1f}) scale({s:.3f}) translate(-16 -16)" '
            f'stroke-width="{STROKE / s:.2f}">\n    <use href="#finch"/>{extra}\n  </g>')
L = birds[0][2]
wind = (f'\n    <path d="M-6.5 12.5 Q3.5 -1.25 16 -3.75 Q28.5 -1.25 38.5 12.5" fill="none" stroke="#a89984" '
        f'stroke-width="{.8 / L:.2f}" stroke-linecap="round" stroke-dasharray="{3 / L:.2f} {2 / L:.2f}"/>')
print(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W:.2f} {H:.2f}" stroke="#282828" stroke-linejoin="round">
  <defs>
    <g id="finch">
      <path d="M14 22 L12 29 L16 27 L20 29 L18 22 Z" fill="#3c3836"/>
      <path d="M1 13 Q8 7 16 13 Q24 7 31 13 Q27 20 16 19 Q5 20 1 13 Z" fill="#3c3836"/>
      <path d="M5 13.5 Q9 11 13 14" fill="none" stroke="#fbf1c7"/>
      <path d="M27 13.5 Q23 11 19 14" fill="none" stroke="#fbf1c7"/>
      <ellipse cx="16" cy="17" rx="4.5" ry="6.5" fill="#d79921"/>
      <circle cx="16" cy="9.5" r="4" fill="#d79921"/>
      <path d="M14.5 6.5 L16 3 L17.5 6.5 Z" fill="#d65d0e"/>
    </g>
  </defs>
  <!-- golden spiral swoop from the top left -->
  <path d="M{" L".join("%.1f %.1f" % p for p in reversed(trail))}" fill="none" stroke="#d5c4a1" stroke-width=".8" stroke-linecap="round" stroke-dasharray="2 2"/>
{chr(10).join(bird(*b) for b in reversed(birds[1:]))}
{bird(*birds[0], wind)}
</svg>''')
