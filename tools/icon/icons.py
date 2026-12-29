import numpy as np, json, os
from PIL import Image, ImageFilter, ImageDraw, ImageFont
os.chdir(os.path.dirname(os.path.abspath(__file__)))
N=1024; pts=json.load(open('pts.json')); rng=np.random.default_rng(4)
Y,X=np.mgrid[0:N,0:N].astype(np.float32); X=X/N; Y=Y/N
def h(c): return np.array([int(c[i:i+2],16)/255 for i in (0,2,4)],np.float32)
def grad(t,*st):
    ks=[k for k,_ in st]; return np.stack([np.interp(t,ks,[h(c)[i] for _,c in st]) for i in range(3)],-1).astype(np.float32)
def blur(a,s):
    lo=Image.fromarray(np.uint8(np.clip(a,0,1)*255)).filter(ImageFilter.GaussianBlur(s)); return np.asarray(lo,np.float32)/255
def noise(seed,o=6,f=3):
    r=np.random.default_rng(seed); out=0; amp=1
    for k in range(o):
        n=f*2**k+1; out=out+amp*np.asarray(Image.fromarray(r.random((n,n),np.float32)).resize((N,N),Image.BICUBIC)); amp*=.52
    return (out-out.min())/(out.max()-out.min())
def stars(n,seed=3):
    r=np.random.default_rng(seed); a=np.zeros((N,N),np.float32)
    for _ in range(n):
        x,y=r.random(2); a+=r.random()**3*np.exp(-((X-x)**2+(Y-y)**2)/(2*(.0009+.0014*r.random())**2))
    return a[...,None]
def flame(p,q,w,seed=0):
    ax,ay,bx,by=p[0],1-p[1],q[0],1-q[1]; dx,dy=bx-ax,by-ay; L=(dx*dx+dy*dy)**.5
    u=((X-ax)*dx+(Y-ay)*dy)/L/L; v=((X-ax)*dy-(Y-ay)*dx)/L
    ww=w*np.clip(1-u*.75,.05,1); g=np.exp(-(v/ww)**2)*np.clip(1-u,0,1)**1.4*np.clip(u/.02+1,0,1)
    return g,np.exp(-(v/(ww*.38))**2)*np.clip(1-u*1.6,0,1)*np.clip(u/.02+1,0,1)
def ship(bg,n,scale=1,off=(0,0),glow='4aa8ff',w=.026,reach=1.0,shadow=.5):
    m=Image.open(f'ship_{n}.png'); s=int(N*scale); m=m.resize((s,s),Image.LANCZOS)
    c=Image.new('RGBA',(N,N)); ox=int((N-s)/2+off[0]*N); oy=int((N-s)/2+off[1]*N); c.paste(m,(ox,oy))
    a=np.asarray(c,np.float32)/255; al=a[...,3:]
    f=lambda p:((p[0]*s+ox)/N,1-((1-p[1])*s+oy)/N)
    sh=blur(np.roll(al[...,0],(22,8),(0,1)),20)[...,None]; bg=bg*(1-shadow*sh)
    for k in 'LR':
        p,q=f(pts[n][k]),f(pts[n][k+'2']); q=(p[0]+(q[0]-p[0])*reach,p[1]+(q[1]-p[1])*reach)
        g,core=flame(p,q,w*scale); bg=bg+g[...,None]*h(glow)*1.3+core[...,None]*np.array([1,.97,.92])
    out=bg*(1-al)+a[...,:3]*al
    for k in 'LR':
        p=f(pts[n][k]); d=(X-p[0])**2+(Y-1+p[1])**2; out=out+(np.exp(-d/(2*(.03*scale)**2))*.55)[...,None]*h(glow)
    return out
def planet():
    bg=grad(X*.5+Y*.6,(0,'050818'),(.5,'0d1440'),(1,'2a1050'))+noise(5)[...,None]**3*h('5a2a9a')*.7+stars(420)
    cx,cy,r=.30,.98,.60; dx,dy=(X-cx)/r,(Y-cy)/r; d=np.sqrt(dx*dx+dy*dy); z=np.sqrt(np.clip(1-d*d,0,1))
    lit=np.clip(dx*.72-dy*.55+z*.42,0,1)**.9; land=noise(11,7,4); sea=grad(land,(0,'063a7a'),(.5,'0f86b8'),(.53,'d8c48a'),(.56,'3f9a4a'),(.75,'7a6a3a'),(1,'f4f4ff'))
    cl=np.clip((noise(23,7,5)-.52)*4,0,.9)[...,None]; ball=(sea*(1-cl)+cl)*lit[...,None]*1.35+(np.clip(1-z,0,1)**2.5*lit)[...,None]*h('6ad0ff')*1.5
    k=np.clip((1-d)*r*N,0,1)[...,None]; halo=np.exp(-np.clip(d-1,0,9)*13)*np.clip(.15+dx*.72-dy*.55,0,1)
    bg=bg*(1-k)+ball*k+(halo*(1-k[...,0]))[...,None]*h('58c0ff')*1.2
    return ship(bg,'planet',.93,(.045,-.045),'4aa8ff',.03,.75)
def sunset():
    bg=grad(Y,(.05,'1b0b4a'),(.35,'7a1a80'),(.55,'f0386a'),(.72,'ffa040'),(1,'ffa040')); hz=.735
    d=np.sqrt((X-.5)**2+(Y-.5)**2); sun=np.clip((.315-d)*N,0,1); sc=grad(Y,(.18,'fff2a0'),(.5,'ffb040'),(.78,'ff3a78'))
    for i in range(6):
        y=.53+i*.036; sun=sun*(1-np.clip((.003+i*.0021-np.abs(Y-y))*N,0,1))
    bg=bg+(np.exp(-np.clip(d-.315,0,9)*9)*.5)[...,None]*h('ff9050'); bg=bg*(1-sun[...,None])+sc*sun[...,None]
    sea=grad(Y,(hz,'b0286a'),(.85,'3a1060'),(1,'12083a')); t=(Y-hz)/(1-hz)
    wv=np.sin(1/(np.clip(t,.001,1)+.12)*42+np.sin(X*19)*1.3+noise(8,5,6)*7); gl=np.exp(-((X-.5)/(.10+.16*np.clip(t,0,1)))**2)*np.clip(wv*2,0,1)
    sea=sea+gl[...,None]*h('ffb060')*.9; k=np.clip((Y-hz)*N,0,1)[...,None]; bg=bg*(1-k)+sea*k
    return ship(bg,'sunset',.93,(.0,-.03),'ffd070',.026,.6,.25)
def emblem():
    bg=grad(X*.45+Y*.6,(0,'25c8ff'),(.5,'0a6cf0'),(1,'0a1f9a')); r=np.sqrt((X-.55)**2+(Y-.42)**2)
    for q in (.24,.36,.48): bg=bg+(np.exp(-((r-q)/.0022)**2)*.28)[...,None]
    bg=bg+np.exp(-(r/.3)**2)[...,None]*.16
    return ship(bg,'emblem',1.06,(.045,-.045),'ffffff',.022,1.25,.6)
def fire():
    a=noise(31,7,4); b=noise(37,7,5); d=np.sqrt((X-.42)**2+(Y-.46)**2)
    t=np.clip(1.22-d*1.75+(a-.5)*1.0+(b-.5)*.45,0,1)
    bg=grad(t,(0,'07070f'),(.3,'1c0c14'),(.48,'7a1606'),(.66,'f0520a'),(.84,'ffb52a'),(1,'fff3c0'))
    r=np.random.default_rng(9); sp=np.zeros((N,N),np.float32)
    for _ in range(90):
        an=r.random()*6.283; q=.2+.38*r.random(); x,y=.42+np.cos(an)*q,.46+np.sin(an)*q; u=(X-x)*np.cos(an)+(Y-y)*np.sin(an); v=-(X-x)*np.sin(an)+(Y-y)*np.cos(an)
        sp+=np.exp(-(u/(.006+.012*r.random()))**2-(v/.0018)**2)
    return ship(bg+sp[...,None]*h('ffc060'),'fire',.94,(.0,.02),'5ab8ff',.024,.6,.6)
def mask():
    u=np.abs((X-.5)/.4023); v=np.abs((Y-.5)/.4023); e=(u**5+v**5)**.2; return np.clip((1-e)*.4023*N+.5,0,1)
M=mask()
def finish(a,n):
    e=blur(M,3); rim=np.clip(M-np.roll(e,5,0),0,1)[...,None]; a=np.clip(a,0,None); a=a+rim*.35
    im=np.dstack([np.clip(a,0,1),M]); sh=blur(np.roll(M,10,0),12)*.35*(1-M); im[...,:3]=im[...,:3]*(M[...,None]>0); im[...,3]=M+sh
    o=Image.fromarray(np.uint8(im*255)); o.save(f'icon_{n}.png'); return o
L=[('1  New world',planet,'planet'),('2  Sunset',sunset,'sunset'),('3  Clean blue',emblem,'emblem'),('4  Explosion',fire,'fire')]
s=Image.new('RGB',(2160,800),(38,40,46)); dr=ImageDraw.Draw(s); F=ImageFont.truetype('/System/Library/Fonts/Avenir Next.ttc',40)
for i,(t,fn,n) in enumerate(L):
    o=finish(fn(),n); x=20+i*535
    for z,px,py in ((520,0,20),(128,60,640),(64,240,672),(32,350,688)):
        q=o.resize((z,z),Image.LANCZOS); s.paste(q,(x+px,py),q)
    dr.text((x+260,585),t,font=F,fill=(240,240,240),anchor='mm')
s.save('choices.png')
