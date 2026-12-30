#!/usr/bin/env python3
"""Draws the deck's pixel font (5x7 dots, capitals only) and puts it into icons.js. Needs nothing but Python."""
import base64, os, struct
G = {
'A':'.###.|#...#|#...#|#####|#...#|#...#|#...#','B':'####.|#...#|#...#|####.|#...#|#...#|####.','C':'.###.|#...#|#....|#....|#....|#...#|.###.',
'D':'####.|#...#|#...#|#...#|#...#|#...#|####.','E':'#####|#....|#....|####.|#....|#....|#####','F':'#####|#....|#....|####.|#....|#....|#....',
'G':'.###.|#...#|#....|#.###|#...#|#...#|.###.','H':'#...#|#...#|#...#|#####|#...#|#...#|#...#','I':'#####|..#..|..#..|..#..|..#..|..#..|#####',
'J':'..###|....#|....#|....#|#...#|#...#|.###.','K':'#...#|#..#.|#.#..|##...|#.#..|#..#.|#...#','L':'#....|#....|#....|#....|#....|#....|#####',
'M':'#...#|##.##|#.#.#|#.#.#|#...#|#...#|#...#','N':'#...#|##..#|##..#|#.#.#|#..##|#..##|#...#','O':'.###.|#...#|#...#|#...#|#...#|#...#|.###.',
'P':'####.|#...#|#...#|####.|#....|#....|#....','Q':'.###.|#...#|#...#|#...#|#.#.#|#..#.|.##.#','R':'####.|#...#|#...#|####.|#.#..|#..#.|#...#',
'S':'.###.|#...#|#....|.###.|....#|#...#|.###.','T':'#####|..#..|..#..|..#..|..#..|..#..|..#..','U':'#...#|#...#|#...#|#...#|#...#|#...#|.###.',
'V':'#...#|#...#|#...#|#...#|#...#|.#.#.|..#..','W':'#...#|#...#|#...#|#.#.#|#.#.#|##.##|#...#','X':'#...#|#...#|.#.#.|..#..|.#.#.|#...#|#...#',
'Y':'#...#|#...#|.#.#.|..#..|..#..|..#..|..#..','Z':'#####|....#|...#.|..#..|.#...|#....|#####',
'0':'.###.|#...#|#...#|#...#|#...#|#...#|.###.','1':'..#..|.##..|#.#..|..#..|..#..|..#..|#####','2':'.###.|#...#|....#|..##.|.#...|#....|#####',
'3':'.###.|#...#|....#|..##.|....#|#...#|.###.','4':'#...#|#...#|#...#|#####|....#|....#|....#','5':'#####|#....|####.|....#|....#|#...#|.###.',
'6':'.###.|#....|#....|####.|#...#|#...#|.###.','7':'#####|....#|....#|...#.|..#..|..#..|..#..','8':'.###.|#...#|#...#|.###.|#...#|#...#|.###.',
'9':'.###.|#...#|#...#|.####|....#|....#|.###.',
' ':'','.':'|||||.##..|.##..',',':'|||||..#..|.#...',':':'|.##..|.##..||.##..|.##..|',';':'|..#..|..#..||..#..|.#...|','!':'..#..|..#..|..#..|..#..|..#..||..#..',
'?':'.###.|#...#|....#|..##.|..#..||..#..',"'":'..#..|..#..|.#...','"':'.#.#.|.#.#.','“':'.#.#.|#.#..','”':'.#.#.|#.#..','‘':'...#.|..#..','’':'..#..|.#...',
'-':'|||.###.','–':'|||#####','—':'|||#####','+':'|..#..|..#..|#####|..#..|..#..','/':'....#|....#|...#.|..#..|.#...|#....|#....','%':'##..#|##..#|...#.|..#..|.#...|#..##|#..##',
'&':'.##..|#..#.|#..#.|.##..|#..##|#..#.|.##.#','(':'...#.|..#..|.#...|.#...|.#...|..#..|...#.',')':'.#...|..#..|...#.|...#.|...#.|..#..|.#...',
'[':'.###.|.#...|.#...|.#...|.#...|.#...|.###.',']':'.###.|...#.|...#.|...#.|...#.|...#.|.###.','·':'|||.##..|.##..','…':'||||||#.#.#','#':'.#.#.|.#.#.|#####|.#.#.|#####|.#.#.|.#.#.',
'@':'.###.|#...#|#.###|#.#.#|#.###|#....|.###.','*':'|#.#.#|.###.|#####|.###.|#.#.#','=':'||#####||#####','<':'...#.|..#..|.#...|#....|.#...|..#..|...#.','>':'.#...|..#..|...#.|....#|...#.|..#..|.#...',
'_':'||||||#####','~':'||.#..#|#.##.','|':'..#..|..#..|..#..|..#..|..#..|..#..|..#..','ß':'.##..|#..#.|#..#.|#.##.|#...#|#...#|#.##.','€':'..###|.#...|####.|.#...|####.|.#...|..###'}
MARKS = {'acute':'...#.|..#..','grave':'.#...|..#..','uml':'.#.#.|','dbl':'..#.#|.#.#.','circ':'..#..|.#.#.','caron':'.#.#.|..#..','tilde':'.#..#|#.##.','ring':'.###.|.#.#.'}
ACC = {'acute':('ÁÉÍÓÚÝ','AEIOUY'),'grave':('ÀÈÌÒÙ','AEIOU'),'uml':('ÄËÏÖÜ','AEIOU'),'dbl':('ŐŰ','OU'),'circ':('ÂÊÎÔÛ','AEIOU'),'caron':('ČŠŽĚŘ','CSZER'),'tilde':('ÃÑÕ','ANO'),'ring':('ÅŮ','AU')}
U = 128  # one dot; 8 dots to the em
def rects(rows, top):
    out = []
    for i, r in enumerate(rows):
        x = 0
        while x < len(r):
            if r[x] != '#': x += 1; continue
            e = x
            while e < len(r) and r[e] == '#': e += 1
            out.append((x*U, (top-i-1)*U, e*U, (top-i)*U)); x = e
    return out
shapes = [('.notdef', rects(['#####','#...#','#...#','#...#','#...#','#...#','#####'], 7))]; cmap = {}
def put(c, r):
    shapes.append((c, r))
    for x in {c, c.lower()} if c != 'ß' else {c}:
        if len(x) == 1: cmap[ord(x)] = len(shapes)-1
for c, g in G.items(): put(c, rects(g.split('|'), 7))
for m, (cs, bs) in ACC.items():
    for c, b in zip(cs, bs): put(c, rects(G[b].split('|'), 7) + rects(MARKS[m].split('|'), 10))
cmap[0xA0] = cmap[32]
glyf, loca = b'', [0]
for _, rs in shapes:
    if rs:
        pts = [p for a, b, c, d in rs for p in ((a, b), (a, d), (c, d), (c, b))]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        g = struct.pack('>hhhhh', len(rs), min(xs), min(ys), max(xs), max(ys)) + b''.join(struct.pack('>H', 4*i+3) for i in range(len(rs))) + b'\0\0' + b'\1'*len(pts)
        for v in (xs, ys):
            p = 0
            for q in v: g += struct.pack('>h', q-p); p = q
        glyf += g + b'\0'*(-len(g) % 4)
    loca.append(len(glyf))
n = len(shapes); adv = 6*U
codes = sorted(cmap); segs = [(c, c, (cmap[c]-c) % 65536) for c in codes] + [(65535, 65535, 1)]; k = len(segs)
p2 = 1
while p2*2 <= k: p2 *= 2
sub = struct.pack('>HHHH', k*2, p2*2, p2.bit_length()-1, (k-p2)*2) + b''.join(struct.pack('>H', s[1]) for s in segs) + b'\0\0' + b''.join(struct.pack('>H', s[0]) for s in segs) + b''.join(struct.pack('>H', s[2]) for s in segs) + b'\0\0'*k
sub = struct.pack('>HHH', 4, len(sub)+6, 0) + sub
names = {1:'Deck Pixel',2:'Regular',3:'Deck Pixel 1',4:'Deck Pixel',5:'Version 1.0',6:'DeckPixel-Regular'}
recs = strs = b''
for i, s in names.items():
    e = s.encode('utf-16-be'); recs += struct.pack('>HHHHHH', 3, 1, 1033, i, len(e), len(strs)); strs += e
T = {
'OS/2': struct.pack('>HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH', 4, adv, 400, 5, 0, 512, 512, 0, 128, 512, 512, 0, 384, 64, 384, 0, b'\0'*10, 3, 0, 0, 0, b'DECK', 64, 32, max(codes), 10*U, -2*U, 0, 10*U, 2*U, 1, 0, 7*U, 7*U, 0, 32, 1),
'cmap': struct.pack('>HHHHI', 0, 1, 3, 1, 12) + sub, 'glyf': glyf,
'head': struct.pack('>IIIIHHqqhhhhHHhhh', 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, 8*U, 0, 0, 0, 0, 5*U, 10*U, 0, 8, 2, 1, 0),
'hhea': struct.pack('>IhhhHhhhhhhhhhhhH', 0x10000, 10*U, -2*U, 0, adv, 0, 0, 5*U, 1, 0, 0, 0, 0, 0, 0, 0, n),
'hmtx': b''.join(struct.pack('>Hh', adv, min([r[0] for r in rs], default=0)) for _, rs in shapes),
'loca': b''.join(struct.pack('>I', x) for x in loca),
'maxp': struct.pack('>IHHHHHHHHHHHHHH', 0x10000, n, 4*max(len(r) for _, r in shapes), max(len(r) for _, r in shapes), 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0),
'name': struct.pack('>HHH', 0, len(names), 6+12*len(names)) + recs + strs, 'post': struct.pack('>IIhhIIIII', 0x30000, 0, 0, 0, 1, 0, 0, 0, 0)}
def csum(b): b += b'\0'*(-len(b) % 4); return sum(struct.unpack('>%dI' % (len(b)//4), b)) % 2**32
off = 12+16*len(T); d = b''; body = b''
for t in sorted(T):
    b = T[t]; d += struct.pack('>4sIII', t.encode(), csum(b), off+len(body), len(b)); body += b + b'\0'*(-len(b) % 4)
p = 1
while p*2 <= len(T): p *= 2
ttf = struct.pack('>IHHHH', 0x10000, len(T), p*16, p.bit_length()-1, len(T)*16-p*16) + d + body
i = ttf.index(struct.pack('>I', 0x5F0F3CF5)) - 4
ttf = ttf[:i] + struct.pack('>I', (0xB1B0AFBA - csum(ttf)) % 2**32) + ttf[i+4:]
f = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'icons.js')
L = [l for l in open(f, encoding='utf-8').read().split('\n') if not l.startswith('const PIXEL_FONT=')]
L.insert(1, "const PIXEL_FONT='" + base64.b64encode(ttf).decode() + "' // drawn by tools/font.py")
open(f, 'w', encoding='utf-8').write('\n'.join(L)); print(n, 'glyphs,', len(ttf), 'bytes')
