"""Traces painted figures out of the reference pages: rough outline in, clean cut-out out."""
import cv2, numpy as np
from PIL import Image
R='art-reference/'; PAGES={1:'01-visual-direction.png',2:'02-heroes-of-sparta.png',3:'03-persian-warriors.png',6:'06-arsenal.png',9:'09-hud-and-menus.png'}
_c={}
def page(n):
    if n not in _c: _c[n]=np.asarray(Image.open(R+PAGES[n]).convert('RGB')).copy()
    return _c[n]
def poly_mask(shape,poly,ox=0,oy=0,k=1):
    m=np.zeros(shape[:2],np.uint8); cv2.fillPoly(m,[np.array([[(x-ox)*k,(y-oy)*k] for x,y in poly],np.int32)],255); return m
def trace(n,poly,pad=8,grow=5,shrink=6,k=2,iters=5,refine=True):
    """Returns (rgb, alpha, (x0,y0)) at k times page scale."""
    P=page(n); xs=[p[0] for p in poly]; ys=[p[1] for p in poly]
    x0,y0,x1,y1=max(0,min(xs)-pad),max(0,min(ys)-pad),min(P.shape[1],max(xs)+pad),min(P.shape[0],max(ys)+pad)
    im=cv2.resize(P[y0:y1,x0:x1],None,fx=k,fy=k,interpolation=cv2.INTER_LANCZOS4)
    m=poly_mask(im.shape,poly,x0,y0,k); el=lambda r:cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*r*k+1,2*r*k+1))
    if refine:
        g=np.full(m.shape,cv2.GC_BGD,np.uint8); g[cv2.dilate(m,el(grow))>0]=cv2.GC_PR_BGD; g[m>0]=cv2.GC_PR_FGD; g[cv2.erode(m,el(shrink))>0]=cv2.GC_FGD
        cv2.grabCut(im[...,::-1].copy(),g,None,np.zeros((1,65)),np.zeros((1,65)),iters,cv2.GC_INIT_WITH_MASK); m=np.where((g==1)|(g==3),255,0).astype(np.uint8)
        c,l,s,_=cv2.connectedComponentsWithStats(m); big=s[1:,4].max(); m=np.where(np.isin(l,[i for i in range(1,c) if s[i,4]>big*.02]),255,0).astype(np.uint8)
    return im,soft(m,k),(x0,y0)
def soft(m,k=2): # one pixel inside the edge, then smooth
    m=cv2.erode(m,np.ones((3,3),np.uint8)); return cv2.GaussianBlur(m,(0,0),.55*k)
def bleed(rgb,a,it=6): # push edge colour outwards so no background halo shows
    m=(a<200).astype(np.uint8)*255; near=cv2.dilate((a>=200).astype(np.uint8),np.ones((3,3)),iterations=it); mm=((m>0)&(near>0)).astype(np.uint8)*255
    out=cv2.inpaint(rgb,mm,3,cv2.INPAINT_TELEA); out[(m>0)&(near==0)]=0; return out
def rgba(rgb,a): return Image.fromarray(np.dstack([bleed(rgb,a),a]))
def crisp(im,amt=.6): b=cv2.GaussianBlur(im,(0,0),1.6); return np.clip(im.astype(float)*(1+amt)-b*amt,0,255).astype(np.uint8)
