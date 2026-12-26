"""Takes out of the printed pages everything that is no word: the frames, the
heads of the surahs, the signs of the ayahs, the basmalas and the small signs.

    python tooling/mushaf_furniture.py

Reads assets/mushaf-vector and the words of assets/mushaf-review-words, as
assets/tasmee-page-words corrects them, and writes
assets/mushaf-furniture/pages.json.gz, which mushaf_furniture.dart reads.
Needs PyMuPDF.
"""
import collections
import glob
import gzip
import json
import os
import re
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor

import fitz

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mushaf_words as mw  # noqa: E402

ROOT = os.path.dirname(HERE)
A = ROOT + '/assets/'
DATA = ROOT + '/lib/features/mushaf/data/'
# The part of each page that the Mushaf shows.
B = {int(m[0]): tuple(map(float, m[1].split(','))) for m in re.findall(
    r'(\d+): Rect.fromLTRB\(([^)]*)\)',
    open(DATA + 'mushaf_safe_fit_bounds.dart', encoding='utf8').read())}
# Where its lines are set apart.
C = {int(m[0]): [[float(v) / 100 for s in c.split(' ') for v in s.split(',')]
                 for c in m[1].split('|')]
     for m in re.findall(r"(\d+): '([^']*)'",
                         open(DATA + 'mushaf_line_cuts.dart', encoding='utf8').read())}


def words(n):
    w={x['key']:x['commands'] for x in mw.unpack(open(glob.glob(f'{A}mushaf-review-words/{n:03}*')[0],'rb').read())['words']}
    f=f'{A}tasmee-page-words/{n:03}.json.gz'
    if os.path.exists(f): w.update({x['key']:x['commands'] for x in json.load(gzip.open(f))['words']})
    return list(w.values())
def subs_cmd(cmds):
    out=[]
    for c in cmds:
        k=c[0]
        if k in('m','M',0): out.append([])
        out[-1]+=c[1:]
    return [s for s in out if s]
def box(s): return (min(s[::2]),min(s[1::2]),max(s[::2]),max(s[1::2]))
def subs_draw(items):
    out=[];last=None
    for it in items:
        if it[0]=='re': r=it[1]; out.append([('m',r.x0,r.y0),('l',r.x1,r.y0),('l',r.x1,r.y1),('l',r.x0,r.y1)]); last=None; continue
        if it[0]=='qu': q=it[1]; out.append([('m',*q.ul),('l',*q.ur),('l',*q.lr),('l',*q.ll)]); last=None; continue
        a=it[1]
        if last is None or abs(a.x-last.x)+abs(a.y-last.y)>1e-3: out.append([('m',a.x,a.y)])
        out[-1].append(('l',*it[2]) if it[0]=='l' else ('c',*it[2],*it[3],*it[4])); last=it[-1]
    return out
def flat(s): return [v for c in s for v in c[1:]]
def one(n):
    d=fitz.open(stream=zlib.decompress(open(f'{A}mushaf-vector/{n:03}.aiz','rb').read()),filetype='pdf')
    known=collections.defaultdict(list)
    total=0
    for w in words(n):
        for s in subs_cmd(w): b=box(s); known[(round(b[0]),round(b[1]))].append(b); total+=1
    def isword(b):
        for dx in(-1,0,1):
            for dy in(-1,0,1):
                for k in known.get((round(b[0])+dx,round(b[1])+dy),()):
                    if max(abs(p-q) for p,q in zip(b,k))<.07: return True
        return False
    l,t,r,b=B[n]; out=[];hit=0;frame=None
    for x in d[0].get_drawings():
        f=x['fill']; role='k' if max(f)<.3 else 'w' if min(f)>.95 else 'g'
        ss=subs_draw(x['items']); keep=[]
        for s in ss:
            q=box(flat(s))
            if role=='k' and isword(q): hit+=1; continue
            keep.append((s,q))
        if not keep: continue
        q=[min(k[1][0] for k in keep),min(k[1][1] for k in keep),max(k[1][2] for k in keep),max(k[1][3] for k in keep)]
        if role=='g' and q[2]-q[0]>280 and q[3]-q[1]>400: frame=[k[1] for k in keep]; continue
        if q[2]<l or q[0]>r or q[3]<t or q[1]>b: continue
        out.append((role,x['even_odd'],[s for s,_ in keep],q))
    return n,out,frame,(hit,total)
def line(n,x,y):
    k=0
    for c in C.get(n,[]):
        h=c[1]
        for i in range(2,len(c),2):
            if c[i]>x: break
            h=c[i+1]
        if y<h: break
        k+=1
    return k

def main():
    with ProcessPoolExecutor(9) as pool:
        R = list(pool.map(one, range(1, 605), chunksize=6))
    # A word that is not found on its page would be printed twice.
    assert all(hit == total for _, _, _, (hit, total) in R)
    I=lambda v:round(v*100)
    known=collections.defaultdict(list); shapes=[]
    def enc(ss,x0,y0,eo):
        """The same sign printed twice differs by a hair: it is kept once."""
        sig=('e' if eo else 'n')+'z'.join(''.join(c[0] for c in s) for s in ss)
        v=[q for s in ss for c in s for i,p in enumerate(c[1:]) for q in [p-(x0 if i%2==0 else y0)]]
        for i,k in known[sig]:
            if max(abs(a-b) for a,b in zip(v,k))<.035: return i
        text=[];last=[0,0]
        for s in ss:
            for c in s:
                n=[]
                for i,p in enumerate(c[1:]): q=I(p-(x0 if i%2==0 else y0)); n.append(q-last[i%2]); last[i%2]=q
                text.append(c[0]+' '.join(map(str,n)).replace(' -','-'))
            text.append('z')
        known[sig].append((len(shapes),v)); shapes.append(('e' if eo else 'n')+''.join(text)); return len(shapes)-1
    pages={}
    for n,o,frame,_ in R:
        stars=[q for r,_,_,q in o if r=='g' and 8<q[2]-q[0]<15 and 11<q[3]-q[1]<20]
        items=[]
        for r,eo,ss,q in o:
            w,h=q[2]-q[0],q[3]-q[1]; cx,cy=(q[0]+q[2])/2,(q[1]+q[3])/2
            instar=any(s[0]<=cx<=s[2] and s[1]<=cy<=s[3] for s in stars)
            role='w' if r=='w' else 'h' if r=='g' and instar and w<9 else 'd' if instar and w<12 and h<9 else 's' if q in stars else 'f' if r=='g' else 'k'
            if role=='h': continue  # A second digit hidden below the first.
            groups=collections.defaultdict(list)
            if role=='k':
                for s in ss: b=box(flat(s)); groups[line(n,(b[0]+b[2])/2,(b[1]+b[3])/2)].append(s)
            else: groups[line(n,cx,cy)]=ss
            for k,g in groups.items():
                b=box([v for s in g for v in flat(s)]); x0,y0=b[0],b[1]
                items.append([role,enc(g,x0,y0,eo),I(x0),I(y0),k])
        # Drawn from the back to the front.
        items.sort(key=lambda i:'fwsdhk'.index(i[0]))
        pages[n]={'frame':[I(v) for v in frame[0]] if frame else None,'items':items}

    data = json.dumps({'version': 1, 'shapes': shapes, 'pages': pages}, separators=(',', ':'))
    with open(A + 'mushaf-furniture/pages.json.gz', 'wb') as f:
        f.write(gzip.compress(data.encode(), 9, mtime=0))
    print(len(pages), 'pages,', len(shapes), 'shapes')


if __name__ == '__main__':
    main()
