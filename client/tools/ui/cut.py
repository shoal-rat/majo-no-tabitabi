#!/usr/bin/env python3
"""Cuts the painted sheets of the interface into pictures (docs/systems/ui.md "Sketchbook").

    python3 tools/ui/cut.py <folder with the sheets> [sheet ...]        writes webp files into assets/ui/

The sheets are original pictures generated for this game (assets/manifest.json), watercolour and ink on plain white,
1536 x 1024 or 1254 square, and are not in the repository:
  compass, witch   one picture                sea      3 x 2: ship, whale, serpent, wind, gulls, lighthouse
  marks   5 x 2: pictures of the sights       bits     4 x 3: washi tapes, pressed flowers, postmark, quill, ink, clip
  pages   3 x 2: one picture a menu page      blots    4 x 2: a wash of paint for each element
  brush   seven brush strokes, black          cover    the painted night of the book's cover
White paper becomes transparent the way thin paint does: the alpha is what the paint takes from the white, so a picture
lies on any paper. Strokes and dabs become white masks to be tinted. Needs numpy, OpenCV and Pillow.
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "")
def load(n):
    im=Image.open(os.path.join(SRC,n+".png"))
    if im.mode=="RGBA": w=Image.new("RGBA",im.size,(255,255,255,255)); w.alpha_composite(im); im=w
    return np.asarray(im.convert("RGB"),np.float32)/255.0
def clear(c, white=0.975):
    """white paper → nothing: the paint alone, as thin as it was laid"""
    c=np.clip(c/white,0,1); a=1.0-c.min(2); a=np.where(a<0.012,0,a)
    rgb=np.where(a[...,None]>1e-4,(c-(1-a[...,None]))/np.maximum(a[...,None],1e-4),1.0)
    return np.dstack([np.clip(rgb,0,1),a])
def groups(c, grow=22, least=900, thr=0.955):
    m=(c.min(2)<thr).astype(np.uint8)
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((2,2),np.uint8))
    d=cv2.dilate(m,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(grow*2+1,grow*2+1)))
    n,l,st,ce=cv2.connectedComponentsWithStats(d)
    out=[]
    for k in range(1,n):
        mm=(l==k)&(m>0)
        if mm.sum()<least: continue
        ys,xs=np.nonzero(mm); out.append((xs.min(),ys.min(),xs.max()+1,ys.max()+1,k,l))
    return out
def grid(bs, cols, rows, W, H):
    r={}
    for b in bs:
        cx=(b[0]+b[2])/2; cy=(b[1]+b[3])/2
        r.setdefault((int(cy/H*rows),int(cx/W*cols)),[]).append(b)
    return r
def save(name, rgba, size, q=90, square=False, pad=0.02):
    h,w=rgba.shape[:2]
    p=int(max(h,w)*pad)+1
    rgba=np.pad(rgba,((p,p),(p,p),(0,0))); h,w=rgba.shape[:2]
    if square:
        s=max(h,w); t=np.zeros((s,s,4),np.float32); y=(s-h)//2; x=(s-w)//2; t[y:y+h,x:x+w]=rgba; rgba=t; h=w=s
    k=min(1.0,size/max(h,w)); pm=rgba.copy(); pm[...,:3]*=pm[...,3:]
    pm=cv2.resize(pm,(max(1,round(w*k)),max(1,round(h*k))),interpolation=cv2.INTER_AREA)
    a=pm[...,3:]; rgb=np.where(a>1e-3,pm[...,:3]/np.maximum(a,1e-3),1.0)
    im=Image.fromarray((np.clip(np.dstack([rgb,a]),0,1)*255+0.5).astype(np.uint8),"RGBA")
    im.save(OUT+name+".webp",quality=q,method=6,exact=True); return im.size, os.path.getsize(OUT+name+".webp")//1024
def cells(sheet, cols, rows, names, size, grow=22, **kw):
    c=load(sheet); H,W=c.shape[:2]; g=grid(groups(c,grow),cols,rows,W,H); lay=clear(c)
    for i,n in enumerate(names):
        if n is None: continue
        bs=g.get((i//cols,i%cols))
        if not bs: print("!! no",n); continue
        x0=min(b[0] for b in bs); y0=min(b[1] for b in bs); x1=max(b[2] for b in bs); y1=max(b[3] for b in bs)
        x0=max(0,x0-3); y0=max(0,y0-3); x1+=3; y1+=3
        cut=lay[y0:y1,x0:x1].copy()
        print(n,save(n,cut,size,**kw))
def do(n):
    if n=="compass": print(save("compass",clear(load(n)),640,square=True,pad=0.0))
    elif n=="witch":
        c=load(n); b=groups(c,40); x0=min(q[0] for q in b);y0=min(q[1] for q in b);x1=max(q[2] for q in b);y1=max(q[3] for q in b)
        print(save("witch",clear(c)[y0-3:y1+3,x0-3:x1+3],420))
    elif n=="sea": cells(n,3,2,["sea_ship","sea_whale","sea_serpent","sea_wind","sea_gulls","sea_light"],340,30)
    elif n=="marks": cells(n,5,2,["mark_grove","mark_flower","mark_wave","mark_arch","mark_spire","mark_mill","mark_roof","mark_hill","mark_ring","mark_cart"],168,7,square=True)
    elif n=="bits": cells(n,4,3,["tape_red","tape_green","tape_ochre","tape_blue","press_corn","press_lavender","press_fern","press_cosmos","postmark","quill","inkpot","clip"],380,11)
    elif n=="pages": cells(n,3,2,["page_map","page_journal","page_spells","page_items","page_wardrobe","page_settings"],460,34)
    elif n=="cover":
        # without the moon (the page's buttons stand there), a little darker and greyer than it was painted: it lies behind
        im=Image.open(os.path.join(SRC,"cover.png")).convert("RGB"); k=im.size[0]/1536
        im=im.crop((int(20*k),int(150*k),int(1516*k),int(987*k))).resize((1536,860),Image.LANCZOS)
        a=np.asarray(im,np.float32)/255; g=a.mean(2,keepdims=True); a=(g+(a-g)*0.84)**1.06*np.array([0.80,0.82,0.80])
        Image.fromarray((np.clip(a,0,1)*255+0.5).astype(np.uint8)).save(OUT+"cover.webp",quality=88,method=6)
    elif n=="blots":
        els=["fire","water","ice","wind","thunder","earth","sun","moon"]
        cells(n,4,2,["blot_"+e for e in els],256,14,square=True,pad=0.0)
        for i,e in enumerate(("water","thunder","earth")):
            im=np.asarray(Image.open(OUT+f"blot_{e}.webp"),np.float32)/255; a=im[...,3]; body=np.median(a[a>0.2]); a=np.clip(a/body*0.62,0,1)
            Image.fromarray((np.dstack([np.ones(a.shape+(3,)),a])*255+.5).astype(np.uint8),"RGBA").save(OUT+f"dab{i}.webp",quality=90,exact=True)
    elif n=="brush":
        c=load(n); a=1-c.mean(2); a[a<0.03]=0; H,W=a.shape
        rows=np.nonzero(a.max(1)>0.12)[0]; cut=np.split(rows,np.nonzero(np.diff(rows)>6)[0]+1); cut=[r for r in cut if len(r)>8]
        print("strokes",len(cut),[len(r) for r in cut])
        for i,r in enumerate(cut[:7]):
            s=a[max(r[0]-2,0):r[-1]+3]; xs=np.nonzero(s.max(0)>0.12)[0]; s=s[:,max(xs[0]-2,0):xs[-1]+3]
            body=np.median(s[s>0.2]); s=np.clip(s/body*(0.74 if i<4 else 0.85),0,1); s=cv2.resize(s,(768 if i<4 else 640,round(s.shape[0]*(768 if i<4 else 640)/s.shape[1])),interpolation=cv2.INTER_AREA)
            nm=("stroke%d"%i) if i<4 else ("dry%d"%(i-4))
            Image.fromarray((np.dstack([np.ones(s.shape+(3,)),s])*255+.5).astype(np.uint8),"RGBA").save(OUT+nm+".webp",quality=90,exact=True); print(nm,s.shape,os.path.getsize(OUT+nm+".webp")//1024)
for n in sys.argv[2:] or ["compass","witch","sea","marks","bits","pages","blots","brush","cover"]: do(n)
