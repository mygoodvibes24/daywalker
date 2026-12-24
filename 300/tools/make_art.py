"""Builds every game texture from the reference pages. Run from the 300 folder: python3 tools/make_art.py"""
import sys, json; sys.path.insert(0,'tools')
from cutlib import *
O='game/assets/'; rng=np.random.default_rng(3); parts={}
E=lambda im: Image.fromarray(im)
def solid(a,keep=.04,low=None): # drops stray specks; low keeps only pieces that reach down to that fraction
    c,l,st,_=cv2.connectedComponentsWithStats((a>60).astype(np.uint8)); m=st[1:,4].max(); ok=[i for i in range(1,c) if st[i,4]>m*keep and (low is None or st[i,1]+st[i,3]>a.shape[0]*low)]
    return AND(a,cv2.dilate(np.isin(l,ok).astype(np.uint8)*255,np.ones((5,5))))
def add(name,rgb,a,piv,ppm,keep=None):
    if keep: a=solid(a,keep)
    _add(name,rgb,a,piv,ppm)
def _add(name,rgb,a,piv,ppm): # piv in pixels of this image; ppm pixels per metre
    ys,xs=np.where(a>8); x0,x1,y0,y1=xs.min(),xs.max()+1,ys.min(),ys.max()+1
    parts[name]=dict(im=np.asarray(rgba(rgb[y0:y1,x0:x1],a[y0:y1,x0:x1])),p=(piv[0]-x0,piv[1]-y0),s=ppm)
def P(poly,o,k): return [((x-o[0])*k,(y-o[1])*k) for x,y in poly]
def fillmask(shape,pts,blur=0):
    m=np.zeros(shape[:2],np.uint8); cv2.fillPoly(m,[np.array(pts,np.int32)],255); return cv2.GaussianBlur(m,(0,0),blur) if blur else m
AND=lambda a,b:(a.astype(float)*b/255).astype(np.uint8); NOT=lambda a:255-a
# ---------- Perseus, from page 2 (back view)
K=2.5
pb=[(606,185),(612,176),(625,174),(640,180),(647,192),(645,205),(642,215),(650,221),(663,229),(668,238),(672,256),(677,275),(683,300),(688,330),(688,345),(687,362),(676,364),(673,350),(671,335),(668,325),(672,360),(675,395),(678,430),(680,450),(676,456),(672,445),(674,465),(672,500),(678,512),(686,522),(660,527),(658,510),(662,490),(655,462),(645,455),(640,470),(625,490),(608,492),(603,465),(601,470),(592,490),(590,505),(590,525),(560,524),(565,512),(574,500),(574,470),(572,450),(574,425),(578,410),(572,402),(570,390),(577,370),(580,350),(572,362),(562,358),(561,345),(563,320),(565,305),(570,292),(574,280),(569,268),(575,245),(580,235),(592,225),(605,219),(610,212),(604,200)]
def trace_f(n,poly,k,**kw):
    im,a,o=trace(n,poly,k=2,**kw); f=k/2; sz=(round(im.shape[1]*f),round(im.shape[0]*f)); return crisp(cv2.resize(im,sz,interpolation=cv2.INTER_LANCZOS4),.45),cv2.resize(a,sz,interpolation=cv2.INTER_AREA),o
im,a,o=trace_f(2,pb,K,grow=4,shrink=6); H=350*K/1.86
gap=fillmask(im.shape,P([(661,268),(666,290),(674,308),(673,330),(666,326),(661,300)],o,K),1); bright=(im.mean(2)>105)&(gap>0); a[cv2.dilate(bright.astype(np.uint8),np.ones((5,5)))>0]=0  # daylight between arm and cape
armR=[(661,226),(672,236),(681,275),(692,325),(694,370),(670,370),(670,335),(666,322),(662,300),(659,280),(656,250)]
armL=[(556,300),(566,262),(586,262),(585,300),(583,345),(578,368),(556,368)]
legL=[(556,398),(606,388),(603,470),(596,530),(554,530)]; legR=[(641,436),(684,436),(684,470),(692,530),(652,530),(650,480)]
mR,mL,gL,gR=[fillmask(im.shape,P(q,o,K),1) for q in(armR,armL,legL,legR)]
hem=fillmask(im.shape,P([(560,360),(585,385),(612,396),(645,428),(684,440),(684,300),(560,300)],o,K))
# split the arm at the elbow so it can swing
up=fillmask(im.shape,P([(640,200),(700,200),(700,300),(640,304)],o,K),2); lo=fillmask(im.shape,P([(640,288),(700,284),(700,380),(640,380)],o,K),2)
add('per_uarm',im,AND(AND(a,mR),up),P([(666,240)],o,K)[0],H); add('per_farm',im,AND(AND(a,mR),lo),P([(678,296)],o,K)[0],H); add('per_larm',im,AND(a,mL),P([(578,272)],o,K)[0],H)
skin=im.copy()
add('per_legl',im,AND(a,gL),P([(588,392)],o,K)[0],H); add('per_legr',im,AND(a,gR),P([(664,440)],o,K)[0],H)
body=AND(AND(AND(AND(a,NOT(mR)),NOT(mL)),NOT(gL)),NOT(gR)); keep=fillmask(im.shape,P([(566,362),(574,362),(600,366),(640,385),(676,420),(682,456),(640,450),(640,436),(610,412),(566,400)],o,K),1); red=((im[...,0].astype(int)-im[...,2]>38)&(keep>0)).astype(np.uint8)*255
body=np.maximum(body,AND(a,cv2.GaussianBlur(cv2.morphologyEx(red,cv2.MORPH_CLOSE,np.ones((9,9))),(0,0),1))); add('per_body',im,body,P([(622,525)],o,K)[0],H,.2)
# ---------- sword and shields
sim,sa,so=trace_f(2,[(196,346),(203,347),(196,360),(192,368),(190,376),(183,380),(176,379),(120,470),(106,474),(111,455),(163,373),(160,362),(168,357),(183,362),(189,352)],3,grow=2,shrink=2)
hilt=fillmask(sim.shape,P([(150,340),(166,352),(163,366),(150,392),(100,420),(100,340)],so,3)); sa[hilt>0]=0
def straighten(im,a,p0,p1,name,ppm,L): # rotates so p0(grip)->p1(tip) points up
    ang=np.degrees(np.arctan2(p1[0]-p0[0],-(p1[1]-p0[1]))); d=int(np.hypot(p1[0]-p0[0],p1[1]-p0[1]))+80; M=cv2.getRotationMatrix2D(p0,ang,1); M[0,2]+=150-p0[0]; M[1,2]+=d-p0[1]; r=cv2.warpAffine(im,M,(300,d+190),flags=cv2.INTER_CUBIC); q=cv2.warpAffine(a,M,(300,d+190)); add(name,r,q,(150,d),ppm)
g0,g1=P([(187,362),(107,472)],so,3); straighten(sim,sa,g0,g1,'sword',np.hypot(g1[0]-g0[0],g1[1]-g0[1])/.8,1)
def disc(n,cx,cy,r,name,k,ppm):
    c=page(n)[cy-r:cy+r,cx-r:cx+r]; c=crisp(cv2.resize(c,None,fx=k,fy=k,interpolation=cv2.INTER_LANCZOS4)); m=np.zeros(c.shape[:2],np.uint8); cv2.circle(m,(c.shape[1]//2,)*2,int(r*k*.985),255,-1); add(name,c,cv2.GaussianBlur(m,(0,0),1),(c.shape[1]/2,)*2,ppm*k); return c,m
c,m=disc(6,233,465,88,'sh_lambda',2,180); disc(6,413,464,91,'sh_medusa',2,186); disc(6,598,466,84,'sh_pegasus',2,172)
yy,xx=np.mgrid[:c.shape[0],:c.shape[1]]; rr=np.hypot(xx-176,yy-176)/173; inn=np.clip(cv2.resize(page(6)[1306:1400,342:438],(c.shape[1],c.shape[0]),interpolation=cv2.INTER_CUBIC).astype(float)*(.95-.5*rr[...,None])*[1.05,.9,.75],0,255); t=np.clip((rr-.86)/.03,0,1)[...,None]; back=(inn*(1-t)+c*t*1.05).clip(0,255).astype(np.uint8)
cv2.line(back,(176,60),(176,292),(58,38,24),22); cv2.line(back,(170,60),(170,292),(120,84,52),4); add('sh_back',back,cv2.GaussianBlur(m,(0,0),1),(176,176),360)
# ---------- Persians, from page 3
pf=[(1018,110),(1030,98),(1050,95),(1068,102),(1073,118),(1070,132),(1074,160),(1095,172),(1105,185),(1115,220),(1118,260),(1123,300),(1124,330),(1130,365),(1135,385),(1122,402),(1118,440),(1108,440),(1115,480),(1120,520),(1112,550),(1104,562),(1100,565),(1118,590),(1100,596),(1085,590),(1072,565),(1055,566),(1022,558),(1018,575),(1008,592),(985,592),(980,582),(998,560),(995,548),(985,530),(976,515),(978,480),(975,465),(968,470),(955,480),(945,498),(930,492),(940,440),(950,370),(954,300),(958,250),(966,232),(963,205),(966,190),(985,190),(984,212),(982,185),(1000,170),(1014,160),(1018,135)]
K=1.7; im,a,o=trace_f(3,pf,K); H=495*K/1.88
def lift(im,k=1.35,b=6): f=im.astype(float); l=f.mean(2,keepdims=True); return np.clip(f*k+b*(l>6)*np.array([1.2,1,.95]),0,255).astype(np.uint8) # the prints are very dark; open the shadows slightly
im=lift(im); spr=fillmask(im.shape,P([(967,214),(984,214),(984,596),(964,596)],o,K)); hand=fillmask(im.shape,P([(952,180),(986,180),(990,214),(1000,236),(988,272),(970,290),(948,292)],o,K),1)
im2=cv2.inpaint(im,spr,5,cv2.INPAINT_TELEA); im2=np.where(spr[...,None]>0,(im2*(.85+.3*rng.random(im2.shape[:2]))[...,None]).clip(0,255).astype(np.uint8),im2)
add('levy_hand',im,AND(a,hand),P([(974,203)],o,K)[0],H); add('levy_body',im2,AND(a,NOT(hand)),P([(1048,590)],o,K)[0],H,.1)
def bronze(im,mask,k=1.0,c=(1.5,1.08,.62)): l=im.astype(float).mean(2,keepdims=True); b=np.clip(l*2.1*np.array(c)*k+np.array([26,17,8]),0,255); t=mask[...,None]/255*.92; return (im*(1-t)+b*t).astype(np.uint8)
mask=fillmask(im.shape,P([(1022,135),(1036,132),(1062,134),(1068,138),(1066,158),(1054,172),(1040,172),(1026,158)],o,K),2); chest=fillmask(im.shape,P([(1014,188),(1082,188),(1084,300),(1002,300),(1004,262)],o,K),3)
add('imm_body',bronze(bronze(im2,chest,.62),mask,1.25,(1.25,1.12,.95)),AND(a,NOT(hand)),P([(1048,590)],o,K)[0],H)
bg=[(496,105),(505,88),(530,75),(560,78),(582,96),(586,115),(580,140),(592,170),(620,180),(648,205),(667,235),(700,252),(740,310),(770,370),(776,420),(765,480),(770,500),(800,545),(830,590),(855,654),(388,654),(400,600),(420,500),(440,425),(410,425),(385,415),(380,395),(385,375),(415,370),(435,345),(450,270),(462,240),(485,215),(500,180),(500,140)]
K=1.4; im,a,o=trace_f(3,bg,K); im=lift(im,1.25,5); el=np.zeros(a.shape,np.uint8); c0=P([(675,388)],o,K)[0]; cv2.ellipse(el,(int(c0[0]),int(c0[1])),(int(95*K),int(158*K)),-13,0,360,255,-1); a=np.maximum(a,cv2.GaussianBlur(el,(0,0),1))
h=a.shape[0]; fade=np.clip((h-12-np.arange(h))/60,0,1)[:,None]; edge=(rng.random((1,a.shape[1]//6+1))); edge=cv2.resize(edge,(a.shape[1],1),interpolation=cv2.INTER_CUBIC); a=(a*np.clip(fade*1.6-edge*.5,0,1)).astype(np.uint8)
H=620*K/1.92; add('guard',im,a,P([(560,690)],o,K)[0],H); parts['guard']['p']=(parts['guard']['p'][0],parts['guard']['im'].shape[0]+6)
gold=cv2.dilate(el,np.ones((3,3))); ch=fillmask(im.shape,P([(470,230),(560,200),(575,420),(470,420)],o,K),4); add('champ',bronze(bronze(im,cv2.GaussianBlur(gold,(0,0),2),1.0),ch,1.0),a,P([(560,690)],o,K)[0],H); parts['champ']['p']=parts['guard']['p']
sp=[(445,93),(447,140),(445,172),(438,186),(432,200),(428,225),(412,300),(402,372),(396,372),(406,300),(420,220),(423,195),(420,175),(428,140)]
im,a,o=trace_f(3,sp,1.7,grow=2,shrink=1,refine=False); im=lift(im,1.5,8); p0,p1=P([(399,372),(446,94)],o,1.7); straighten(im,a,p0,p1,'_sp',1,1)
q=parts.pop('_sp'); si=q['im']; hd=si[:]; Ls=si.shape[0]; row=si[int(Ls*.86):int(Ls*.93)]; shaft=np.concatenate([row if i%2 else row[::-1] for i in range(16)]); full=np.concatenate([si[:int(Ls*.93)],shaft])[:int(Ls*2.05)]; parts['spear']=dict(im=full,p=(q['p'][0],full.shape[0]*.52),s=full.shape[0]/2.15)
# curved blade, page 6
im,a,o=trace_f(6,[(572,182),(582,176),(597,180),(598,190),(592,196),(590,236),(600,242),(598,250),(583,250),(576,290),(560,328),(520,362),(530,335),(545,300),(552,250),(545,246),(548,238),(570,238),(576,200)],2,grow=2,shrink=3); g0,g1=P([(582,212),(522,360)],o,2); straighten(im,a,g0,g1,'sabre',np.hypot(g1[0]-g0[0],g1[1]-g0[1])/.82,1)
# ---------- the extra sheet (already transparent); graded to sit beside the painted pages
G=np.asarray(Image.open(R+'extra-enemies-generated.png').convert('RGBA')); q=1.056
paint=cv2.resize(cv2.cvtColor(page(2)[165:282,498:566],cv2.COLOR_RGB2GRAY).astype(np.float32),(260,1150),interpolation=cv2.INTER_CUBIC); paint=paint-cv2.GaussianBlur(paint,(0,0),12); paint=np.tile(np.hstack([paint,paint[:,::-1]]),(2,6))[:G.shape[0],:G.shape[1]]
def gen(box,k=1,dark=1.0):
    x0,y0,x1,y1=[int(v*q) for v in box]; g=G[y0:y1,x0:x1]; rgb=g[...,:3].astype(float); l=rgb.mean(2,keepdims=True); rgb=l+(rgb-l)*.88; rgb=rgb/255; rgb=(rgb*.55+rgb*rgb*(3-2*rgb)*.45)*255*[1.02,.95,.88]*dark; rgb=rgb*(1+paint[y0:y1,x0:x1,None]*.012)
    n=(int(rgb.shape[1]*k),int(rgb.shape[0]*k)); return cv2.resize(rgb.clip(0,255).astype(np.uint8),n,interpolation=cv2.INTER_AREA),cv2.resize(g[...,3],n,interpolation=cv2.INTER_AREA),(x0,y0)
def gp(pts,o,k): return [((x*q-o[0])*k,(y*q-o[1])*k) for x,y in pts]
k=.8; box=(120,890,615,1640); im,a,o=gen(box,k,1.02); H=735*q*k/1.95
arm=fillmask(im.shape,gp([(418,1066),(440,1066),(468,1085),(500,1180),(548,1250),(548,1312),(498,1312),(478,1235),(440,1195),(414,1130)],o,k)); ln=gp([(598,890),(566,1050),(456,1588)],o,k); ln=[(int(x),int(y)) for x,y in ln]; cv2.line(arm,ln[0],ln[1],255,int(46*k)); cv2.line(arm,ln[1],ln[2],255,int(19*k)); arm=np.maximum(arm,fillmask(im.shape,gp([(505,890),(615,890),(615,1500),(505,1360)],o,k)))
add('spa_arm',im,AND(a,arm),gp([(438,1098)],o,k)[0],H); hole=AND(a,arm); inner=fillmask(im.shape,gp([(400,1060),(440,1075),(442,1240),(400,1240)],o,k)); im2=cv2.inpaint(im,AND(hole,inner),4,cv2.INPAINT_TELEA); nb=np.maximum(AND(a,NOT(arm)),AND(hole,inner)); piv=gp([(350,1625)],o,k)[0]; add('spa_body',im2,nb,piv,H,.03)
helm=fillmask(im.shape,gp([(290,890),(440,890),(432,1050),(400,1052),(352,1046),(330,1046),(306,1062),(290,1040)],o,k),1)
for nm,n2,poly,tint in(('king_body',2,[(113,815),(117,800),(118,790),(128,782),(140,776),(158,777),(163,790),(164,803),(166,815),(164,825),(155,828),(158,835),(128,838),(128,822)],1),('vet_body',2,[(918,858),(916,840),(920,830),(935,824),(950,822),(960,830),(964,843),(967,858),(964,868),(955,872),(958,880),(935,878),(935,865),(925,868)],.86)):
    hi,ha,_=trace(n2,poly,grow=4,shrink=3); f=(118*q*k)/hi.shape[0]*1.3; hi=crisp(cv2.resize(hi,None,fx=f,fy=f,interpolation=cv2.INTER_CUBIC)); ha=cv2.resize(ha,(hi.shape[1],hi.shape[0])); red=(hi[...,0].astype(int)-hi[...,1]>70)&(np.arange(hi.shape[0])[:,None]>hi.shape[0]*.8); ha[red]=0
    b=im2.copy().astype(float)*tint; ba=AND(nb,NOT(helm)); cx,cy=gp([(382,1004)],o,k)[0]; x=int(cx-hi.shape[1]/2); y=int(cy-hi.shape[0]/2); t=ha[...,None]/255.; sl=np.s_[y:y+hi.shape[0],x:x+hi.shape[1]]; b[sl]=b[sl]*(1-t)+hi*t; ba[sl]=np.maximum(ba[sl],ha); add(nm,b.clip(0,255).astype(np.uint8),ba,piv,H,.03)
k=.85; im,a,o=gen((1640,850,2080,1650),k,.92); add('archer',im,a,gp([(1820,1632)],o,k)[0],645*q*k/1.88)
im,a,o=gen((775,895,1355,1645),k,.95); add('rider',im,a,gp([(1110,1628)],o,k)[0],725*q*k/2.75)
k=1; im,a,o=gen((325,15,815,820),k,.98); add('elephant',im,a,gp([(600,800)],o,k)[0],785*q*k/5.4)
im,a,o=gen((1305,40,1895,820),k,1.0); mace=fillmask(im.shape,gp([(1305,40),(1512,40),(1512,215),(1475,240),(1480,310),(1512,300),(1540,330),(1532,392),(1470,395),(1500,585),(1445,585),(1395,390),(1395,320)],o,k),1)
H=765*q/3.7; add('giant_arm',im,AND(a,mace),gp([(1540,335)],o,k)[0],H); add('giant',im,AND(a,NOT(mace)),gp([(1670,805)],o,k)[0],H,.1)
# ---------- scenery cut-outs
def scene(n,poly,k,name,ppm,piv,refine=True,**kw): im,a,o=trace(n,poly,k=k,refine=refine,**kw); im=crisp(im,.4); add(name,im,a,P([piv],o,k)[0],ppm)
im,a,o=trace(3,[(772,10),(778,18),(800,40),(840,60),(893,78),(890,150),(893,200),(893,310),(868,292),(780,285),(778,240)],k=1.5 and 2,grow=2,shrink=3); add('banner',lift(im,1.35),a,P([(776,14)],o,2)[0],150)
cols=page(9)[520:655,183:277]
def scrub(n,poly,k,name,ppm,piv,feather=0,**kw):
    im,a,o=trace(n,poly,k=k,**kw)
    if feather: h=a.shape[0]; a=(a*np.clip((h-np.arange(h))/(feather*k),0,1)[:,None]).astype(np.uint8)
    add(name,crisp(im,.4),a,P([piv],o,k)[0],ppm)
scrub(9,[(187,545),(205,542),(210,528),(222,522),(248,525),(272,540),(272,552),(266,556),(270,628),(276,640),(276,652),(184,652),(186,600),(192,560)],3,'ruin',72,(232,652),12,grow=3,shrink=3)
scrub(1,[(886,622),(905,610),(930,612),(954,618),(956,628),(950,632),(950,690),(966,696),(985,710),(905,710),(893,690),(888,650),(880,640)],3,'seagate',60,(915,708),14,grow=3,shrink=3)
# the Persian host on the ridge
f=page(3)[765:946,945:1275]; g=cv2.resize(f,None,fx=3,fy=3,interpolation=cv2.INTER_CUBIC); lum=g.mean(2); al=np.clip((92-lum)*4.2,0,255).astype(np.uint8); al[-30:]=np.maximum(al[-30:],0); hh=al.shape[0]; al=(al*np.clip((hh-np.arange(hh))/70,0,1)[:,None]*np.clip(np.minimum(np.arange(al.shape[1]),al.shape[1]-np.arange(al.shape[1]))/40,0,1)).astype(np.uint8); al=solid(al,.004,.8); add('host',lift(g,1.2),al,(al.shape[1]/2,hh-30),118)
# ---------- pack
def pack(W=4096,pad=6):
    items=sorted(parts.items(),key=lambda t:-t[1]['im'].shape[0]); x=y=pad; rowh=0; pos={}
    for n,p in items:
        h,w=p['im'].shape[:2]
        if x+w+pad>W: x=pad; y+=rowh+pad*2; rowh=0
        pos[n]=(x,y); x+=w+pad*2; rowh=max(rowh,h)
    Hh=2048 if y+rowh+pad<=2048 else 4096; A=np.zeros((Hh,W,4),np.uint8); J={}
    for n,p in items:
        h,w=p['im'].shape[:2]; x,y=pos[n]; A[y:y+h,x:x+w]=p['im']; J[n]=[x,y,w,h,round(float(p['p'][0]),1),round(float(p['p'][1]),1),round(float(p['s']),2)]
    print('atlas',A.shape,y+rowh); Image.fromarray(A).save(O+'figures.webp',quality=88,alpha_quality=92,method=5); open('game/js/parts.js','w').write('// Written by tools/make_art.py: where each cut-out sits in figures.webp\nexport default '+json.dumps({'w':W,'h':Hh,'parts':J}).replace('], ','],\n')+';\n'); return A
A=pack()
# ---------- sky, temple, rock and ground
def quilt(src,W,H,B=48,ov=16,tries=60,tile=True): # image quilting: grows a texture out of a painted swatch
    src=src.astype(np.float32); st=B-ov; nx,ny=W//st,H//st; out=np.zeros((ny*st+B,nx*st+B,3),np.float32); w=np.zeros(out.shape[:2]+(1,),np.float32); r=np.minimum(np.arange(B)+1,np.arange(B)[::-1]+1)/ov; r=np.clip(r,0,1); r=r*r*(3-2*r); win=(r[:,None]*r[None])[...,None]+1e-4
    for j in range(ny):
        for i in range(nx):
            y,x=j*st,i*st; best=None; cur=out[y:y+B,x:x+B]/np.maximum(w[y:y+B,x:x+B],1e-6); known=w[y:y+B,x:x+B]>1e-5
            for _ in range(tries):
                a,b=rng.integers(0,src.shape[0]-B+1),rng.integers(0,src.shape[1]-B+1); p=src[a:a+B,b:b+B]; e=(((p-cur)**2)*known).sum()
                if best is None or e<best[0]: best=(e,p)
                if not known.any(): break
            out[y:y+B,x:x+B]+=best[1]*win; w[y:y+B,x:x+B]+=win
    out/=np.maximum(w,1e-6); o=out[:ny*st,:nx*st].copy()
    if tile: # fold the overhang back so it repeats
        t=np.linspace(0,1,ov)[:,None,None]; o[:ov]=o[:ov]*t+out[ny*st:ny*st+ov,:nx*st]*(1-t); t=t.transpose(1,0,2); o[:,:ov]=o[:,:ov]*t+out[:ny*st,nx*st:nx*st+ov]*(1-t)
    return o.clip(0,255).astype(np.uint8)
def flat(im,s=40,mean=None): f=im.astype(float); l=cv2.GaussianBlur(f,(0,0),s); return np.clip(f-l+(f.mean((0,1)) if mean is None else mean),0,255).astype(np.uint8)
rock=quilt(page(1)[300:462,655:790],384,384,54,18); Image.fromarray(crisp(cv2.resize(flat(rock,60),(1024,1024),interpolation=cv2.INTER_CUBIC),.5)).save(O+'rock.jpg',quality=84)
base=quilt(page(2)[165:282,500:565],420,420,44,18); base=cv2.resize(base,(1024,1024),interpolation=cv2.INTER_CUBIC).astype(float); base=(base-cv2.GaussianBlur(base,(0,0),70))*.95+np.array([150,127,103]); sw=cv2.resize(page(9)[663:702,440:602],None,fx=2.6,fy=2.6,interpolation=cv2.INTER_CUBIC).astype(float)
for _ in range(150): # scatter painted stones and shadows
    a,b=int(rng.integers(24,46)),int(rng.integers(60,130)); y,x=rng.integers(0,sw.shape[0]-a),rng.integers(0,sw.shape[1]-b); q2=sw[y:y+a,x:x+b][:,::int(rng.choice([-1,1]))]; yy,xx=np.mgrid[:a,:b]; w2=np.clip(1.15-np.hypot((yy-a/2)/(a/2),(xx-b/2)/(b/2))*1.15,0,1)[...,None]; Y,X=rng.integers(0,1024),rng.integers(0,1024); iy,ix=np.ix_((np.arange(a)+Y)%1024,(np.arange(b)+X)%1024); base[iy,ix]=base[iy,ix]*(1-w2*.8)+q2*w2*.8
Image.fromarray(crisp(base.clip(0,255).astype(np.uint8),.4)).save(O+'ground.jpg',quality=84)
s=page(3)[666:766,946:1270]; s=np.concatenate([s,s[:,::-1]],1); s=cv2.resize(s,(2048,620),interpolation=cv2.INTER_CUBIC).astype(float); st=page(2)[165:282,498:566]; st=np.vstack([np.hstack([st,st[:,::-1]]),np.hstack([st,st[:,::-1]])[::-1]]); st=cv2.resize(st,None,fx=2.4,fy=2.4,interpolation=cv2.INTER_CUBIC).astype(float).mean(2); st-=cv2.GaussianBlur(st,(0,0),14); st=np.tile(st,(3,9))[:620,:2048]; s=np.clip(s*1.12+st[...,None]*.75,0,255)
def ghost(n,box,cx,cy,w,op): # a god in the clouds
    im=page(n)[box[1]:box[3],box[0]:box[2]]; h=int(w*im.shape[0]/im.shape[1]); im=cv2.resize(im,(w,h),interpolation=cv2.INTER_CUBIC).astype(float); m=np.zeros((h,w),np.float32); cv2.ellipse(m,(w//2,h//2),(int(w*.36),int(h*.36)),0,0,360,1,-1); m=cv2.GaussianBlur(m,(0,0),w*.075)[...,None]*op; x,y=cx-w//2,cy-h//2; ya=max(0,-y); R0=s[y+ya:y+h,x:x+w]; s[y+ya:y+h,x:x+w]=R0*(1-m[ya:ya+R0.shape[0]])+im[ya:ya+R0.shape[0]]*m[ya:ya+R0.shape[0]]
ghost(1,(735,32,985,215),1500,190,620,.92); ghost(1,(20,185,360,440),470,230,560,.62); Image.fromarray(s.astype(np.uint8)).save(O+'sky.jpg',quality=86)
ac=page(1)[180:600,575:1055]; im=cv2.resize(ac,None,fx=2.4,fy=2.4,interpolation=cv2.INTER_LANCZOS4)
line=[(640,600),(634,330),(606,312),(600,296),(608,290),(610,272),(634,262),(638,240),(645,262),(660,250),(664,218),(670,250),(676,222),(684,244),(712,224),(716,212),(732,202),(762,192),(796,202),(826,222),(824,246),(842,240),(882,256),(882,272),(890,284),(892,236),(898,236),(900,300),(908,278),(912,302),(926,280),(930,300),(952,292),(966,298),(968,318),(1000,306),(1036,292),(1042,300),(1044,345),(1055,350),(1055,600)]
m=fillmask(im.shape,[((x-575)*2.4,(y-180)*2.4) for x,y in line]); gc=np.where(cv2.erode(m,np.ones((25,25)))>0,1,np.where(m>0,3,2)).astype(np.uint8); gc[cv2.dilate(m,np.ones((13,13)))==0]=0; cv2.grabCut(im[...,::-1].copy(),gc,None,np.zeros((1,65)),np.zeros((1,65)),3,cv2.GC_INIT_WITH_MASK); m=soft(np.where((gc==1)|(gc==3),255,0).astype(np.uint8),2)
yy,xx=np.mgrid[:im.shape[0],:im.shape[1]]; X=xx/2.4+575; Y=yy/2.4+180; low=np.clip((560-Y)/110,0,1)*np.clip((X-628+np.clip(330-Y,0,60))/40,0,1)*np.clip((1055-X)/40,0,1); capecut=np.clip((np.interp(X,[575,745,790,805,850,872],[444,448,470,494,520,640])-Y)/26,0,1); m=(m*low*capecut).astype(np.uint8); Image.fromarray(np.dstack([crisp(im,.4),m])).save(O+'temple.webp',quality=86)
# ---------- interface pictures
def crop(n,b,name,w,q=86): im=Image.fromarray(page(n)[b[1]:b[3],b[0]:b[2]]); im=im.resize((w,round(w*im.height/im.width)),Image.LANCZOS); im.save(O+name,quality=q)
crop(1,(0,196,1055,1180),'menu.jpg',1055,84); crop(9,(548,1062,746,1249),'pause.jpg',560); crop(2,(706,132,1055,384),'wrath.jpg',900); crop(9,(823,1331,872,1417),'stone.jpg',196); crop(9,(990,1333,1034,1416),'parchment.jpg',176); crop(9,(49,478,113,540),'portrait.jpg',192); crop(1,(505,1296,745,1440),'fallen.jpg',720)
for n,b in dict(laurel=(548,850,660,934),sandals=(655,836,772,955),gorgon=(764,768,945,955),amulet=(962,770,1034,946)).items():
    im=E(page(6)[b[1]:b[3],b[0]:b[2]]); z=max(im.size); c=Image.new('RGB',(z,z),(30,25,22)); c.paste(im,((z-im.width)//2,(z-im.height)//2)); c.resize((192,192),Image.LANCZOS).save(O+f'relic-{n}.jpg',quality=86)
for n,(x,y,r) in dict(medusa=(413,464,90),**{'lambda':(233,465,87)},pegasus=(598,466,83)).items(): crop(6,(x-r,y-r,x+r,y+r),f'shield-{n}.jpg',192)
# preview
if len(sys.argv)>1:
    b=Image.new('RGB',(A.shape[1],A.shape[0]),(70,140,90)); f=Image.fromarray(A); b.paste(f,(0,0),f); b.thumbnail((2000,2000)); b.save(sys.argv[1]+'/atlas.png'); t=Image.open(O+'sky.jpg').copy(); ac=Image.open(O+'temple.webp'); t.paste(ac.resize((900,788)),(650,20),ac.resize((900,788))); r=Image.open(O+'rock.jpg').resize((500,500)); w=Image.new('RGB',(2048,1130)); w.paste(t,(0,0)); w.paste(r,(0,625)); w.paste(Image.open(O+'ground.jpg').resize((500,500)),(510,625)); w.paste(Image.open(O+'wrath.jpg').resize((600,433)),(1030,625)); w.save(sys.argv[1]+'/env.png')
