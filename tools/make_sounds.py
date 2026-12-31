"""Makes the sounds we could not find free: gun, explosion, tearing metal, stall warning, rewind. Own work."""
import numpy as np, wave, os
R=44100; rng=np.random.default_rng(4)
OUT=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),"assets","sounds")
def low(x,hz):
    f=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(f/(1+(q/hz)**4),len(x))
def band(x,a,b): return low(x,b)-low(x,a)
def save(n,x,loop=False):
    x=np.tanh(x/np.max(np.abs(x))*1.4)/np.tanh(1.4)*.92; x[-300:]*=1 if loop else np.linspace(1,0,300)
    w=wave.open(os.path.join(OUT,n+".wav"),"wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype("<i2").tobytes()); w.close()
t=lambda s: np.arange(int(R*s))/R
a=t(4.5); n=rng.standard_normal(len(a))
save("explosion", low(n,2500)*np.exp(-a*16)*3+low(n,420)*np.exp(-a*2.2)*7+low(n,90)*np.exp(-a*1.1)*16+np.sin(2*np.pi*(34*a+22*(1-np.exp(-a*7))))*np.exp(-a*3)*1.6)
a=t(.22); n=rng.standard_normal(len(a))
save("gun", band(n,300,5200)*np.exp(-a*38)*2+np.sin(2*np.pi*(70*a+9*(1-np.exp(-a*50))))*np.exp(-a*22)*1.5)
a=t(1.6); n=rng.standard_normal(len(a)); x=np.zeros(len(a))
for f in (310,487,733,1190,1710,2630): x+=np.sin(2*np.pi*f*a*(1+.05*np.sin(a*rng.uniform(5,19)))+n.cumsum()*.01)*np.exp(-a*rng.uniform(3,7))
save("tear", x*.5+band(n,700,6000)*np.exp(-a*6)*3+low(n,200)*np.exp(-a*5)*8)
a=t(.5); save("stall", np.where((a%.25)<.15,1,0)*np.sign(np.sin(2*np.pi*620*a))*.4+np.sin(2*np.pi*620*a)*np.where((a%.25)<.15,1,0)*.4)
a=t(1.4); n=rng.standard_normal(len(a)); save("rewind", np.sin(2*np.pi*(120*a+190*a*a))*.5*(a/1.4)+band(n,300,3000)*(a/1.4)**2*2)
a=t(.3); n=rng.standard_normal(len(a)); save("hit", band(n,900,7000)*np.exp(-a*40)*3+np.sin(2*np.pi*410*a)*np.exp(-a*18)*.8+np.sin(2*np.pi*1130*a)*np.exp(-a*25)*.5+low(n,300)*np.exp(-a*16)*6)
a=t(1.6); n=rng.standard_normal(len(a)); save("missile", band(n,200,3800)*np.minimum(a*30,1)*np.exp(-a*2.6)*2+low(n,160)*np.exp(-a*3)*8)
a=t(1.1); n=rng.standard_normal(len(a)); save("flares", sum(np.where(a>k*.07,band(n,1200,7000)*np.exp(-np.maximum(a-k*.07,0)*16),0) for k in range(8)))
a=t(1.3); n=rng.standard_normal(len(a)); save("flak", low(n,700)*np.exp(-a*9)*5+low(n,150)*np.exp(-a*4)*8)
a=t(.6); save("warn_lock", np.where((a%.3)<.07,np.sin(2*np.pi*880*a),0)+1e-5)
a=t(.4); save("warn_missile", np.where((a%.1)<.055,np.sin(2*np.pi*1250*a)+.4*np.sin(2*np.pi*2500*a),0)+1e-5)
a=t(2.6); save("bell", sum(np.sin(2*np.pi*392*m*a)*np.exp(-a*d)*g for m,d,g in ((1,1.7,1),(2.0,2.4,.55),(2.76,3.6,.35),(5.4,6,.22),(8.9,9,.1),(.5,1.3,.4)))*np.minimum(a*400,1))
a=t(3.0); save("wake", (np.sin(2*np.pi*(49*a-3*a*a/3))+.6*np.sin(2*np.pi*73.4*a+1.5*np.sin(2*np.pi*3*a))+.4*np.sin(2*np.pi*98.6*a))*np.minimum(a*2.5,1)*np.exp(-a*.9)+low(rng.standard_normal(len(a)),240)*np.exp(-a*1.6)*3)
a=t(5.0); n=rng.standard_normal(len(a)); roll=np.interp(a,np.linspace(0,5,26),rng.uniform(.25,1,26)); save("thunder", band(n,500,5000)*np.exp(-a*22)*2.5+low(n,320)*np.exp(-a*1.5)*roll*6+low(n,75)*np.exp(-a*.75)*roll*15)
a=t(4.0); n=rng.standard_normal(len(a)+R//2); r=band(n,900,9000); f=np.linspace(0,1,R//2); r[:R//2]=r[:R//2]*f**.5+r[len(a):]*(1-f)**.5; x=r[:len(a)]; w=wave.open(os.path.join(OUT,"rain.wav"),"wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x/np.max(np.abs(x))*30000).astype("<i2").tobytes()); w.close()

# ---- one voice for each kind of gun
def thump(a,f0,f1,k,d): return np.sin(2*np.pi*(f1*a+(f0-f1)/k*(1-np.exp(-a*k))))*np.exp(-a*d)
a=t(.13); n=rng.standard_normal(len(a)); save("gun_spinner", band(n,900,8000)*np.exp(-a*70)*2.2+thump(a,320,110,60,45)*1.1)
a=t(.75); n=rng.standard_normal(len(a)); save("gun_scatter", band(n,250,6500)*np.exp(-a*20)*3+low(n,350)*np.exp(-a*9)*6+thump(a,170,46,30,9)*2.4+np.where(a>.30,band(n,1500,6000)*np.exp(-np.maximum(a-.30,0)*60)*.5,0))
a=t(.3); n=rng.standard_normal(len(a)); f=np.cumsum(2600*np.exp(-a*13)+260)/R; save("gun_lance", np.sin(2*np.pi*f+1.6*np.sin(2*np.pi*f*1.5))*np.exp(-a*13)+band(n,3000,9000)*np.exp(-a*45)*.8)
a=t(1.9); n=rng.standard_normal(len(a)); save("gun_rail", band(n,1200,12000)*np.exp(-a*55)*5+low(n,500)*np.exp(-a*6)*7+thump(a,260,32,14,3.4)*3.2+np.sin(2*np.pi*np.cumsum(900*np.exp(-a*2.2)+90)/R)*np.exp(-a*3.6)*.55+low(n,120)*np.exp(-a*2.3)*12)
a=t(.45); n=rng.standard_normal(len(a)); f=np.cumsum(95+430*np.exp(-a*9))/R; save("gun_pulse", np.sin(2*np.pi*f+2.2*np.sin(2*np.pi*f*.5))*np.minimum(a*160,1)*np.exp(-a*9)*1.6+band(n,300,1500)*np.exp(-a*22)*.7)
a=t(.16); n=rng.standard_normal(len(a)); save("gun_quiet", band(n,180,1300)*np.minimum(a*500,1)*np.exp(-a*34)*2.4+thump(a,150,75,40,38)*.6+np.where(a>.055,band(n,2500,6000)*np.exp(-np.maximum(a-.055,0)*160)*.45,0))
# ---- things blowing up and coming down
def crackle(a,rate,start=0.0):
    x=np.zeros(len(a)); 
    for p in rng.uniform(start,a[-1],int(rate*a[-1])):
        i=int(p*R); m=min(len(a)-i,int(R*.03)); x[i:i+m]+=rng.standard_normal(m)*np.exp(-np.arange(m)/R*220)*rng.uniform(.2,1)*np.exp(-p*.9)
    return x
for name,s0,d,c in (("explosion_2",.0,1.6,26),("explosion_3",.11,1.3,14)):
    a=t(4.2); n=rng.standard_normal(len(a)); x=low(n,5200)*np.exp(-a*24)*4+low(n,520)*np.exp(-a*(d+1))*8+low(n,85)*np.exp(-a*d*.7)*18+thump(a,120,27,9,2.6)*3+band(crackle(a,c),500,8000)*2.4
    if s0: q=np.maximum(a-s0,0); x+=np.where(a>s0,low(n[::-1],3000)*np.exp(-q*15)*4+low(n[::-1],200)*np.exp(-q*3)*9,0)
    save(name,x)
a=t(4.5); n=rng.standard_normal(len(a)); save("boom_far", low(n,150)*np.minimum(a*14,1)*np.exp(-a*1.5)*12+low(n,60)*np.minimum(a*8,1)*np.exp(-a*.9)*18)
a=t(1.1); n=rng.standard_normal(len(a)); save("pop", low(n,2600)*np.exp(-a*22)*4+low(n,260)*np.exp(-a*7)*7+thump(a,150,48,20,10)*1.5)
a=t(4.6); n=rng.standard_normal(len(a)); x=low(n,3500)*np.exp(-a*17)*4+low(n,300)*np.exp(-a*1.7)*9+low(n,70)*np.exp(-a*.9)*20+band(crackle(a,20,.15),300,6000)*3
for f in (173,291,418,655,977): x+=np.sin(2*np.pi*f*a*(1+.03*np.sin(a*rng.uniform(4,14))))*np.exp(-np.maximum(a-.05,0)*rng.uniform(4,8))*.35
save("crash",x)
a=t(7.0); n=rng.standard_normal(len(a)); roll=np.interp(a,np.linspace(0,7,50),rng.uniform(.35,1,50)); env=np.minimum(a*1.6,1)*np.exp(-np.maximum(a-2.6,0)*.95)
save("collapse", low(n,95)*env*roll*22+low(n,480)*env*roll*6+band(crackle(a,75),180,3800)*env*5+low(n,2500)*np.exp(-a*13)*3)
a=t(7.5); n=rng.standard_normal(len(a)); save("blast_huge", low(n,4000)*np.exp(-a*13)*4+low(n,330)*np.exp(-a*1.1)*9+low(n,60)*np.exp(-a*.55)*26+thump(a,90,20,4,1.1)*4+band(crackle(a,16,.3),300,5000)*3)
a=t(4.2); n=rng.standard_normal(len(a)); f=np.cumsum(1050-560*(a/4.2)**1.2+14*np.sin(2*np.pi*5.3*a))/R; save("falling", (np.sin(2*np.pi*f)*.5+np.sin(4*np.pi*f)*.22+band(n,350,2400)*1.5)*np.minimum(a*2.2,1)*np.minimum((4.2-a)*1.4,1))
# wheels: rubber squealing on touchdown (two sets, a moment apart), the legs locking down, and rolling
def squeal(a,at,f0,d):
    b=np.maximum(a-at,0); on=(a>=at)*np.minimum(b*90,1)*np.exp(-b*d); wob=1+.035*np.sin(2*np.pi*23*b)+.02*np.sin(2*np.pi*37*b)
    ph=2*np.pi*np.cumsum(f0*(1-.22*np.minimum(b*1.6,1))*wob)/R
    return on*(np.sin(ph)+.6*np.sin(2.02*ph)+.4*np.sin(3.05*ph)+.25*np.sin(4.9*ph))
a=t(1.5); n=rng.standard_normal(len(a)); save("screech", squeal(a,.0,1180,5.0)*.8+squeal(a,.03,1510,6.5)*.5+squeal(a,.26,980,4.2)*.6+band(n,900,5000)*np.exp(-a*4.5)*2.2+low(n,180)*np.exp(-a*9)*14)
a=t(1.3); n=rng.standard_normal(len(a)); save("gear", band(n,150,900)*np.minimum(a*6,1)*(a<.85)*.7+np.sin(2*np.pi*(150*a+40*a*a))*(a<.85)*.25*np.minimum(a*6,1)+sum(np.where(a>k,(band(n,300,3500)*3+low(n,260)*8)*np.exp(-np.maximum(a-k,0)*34),0) for k in (.03,.86,.94)))
a=t(2.0); n=rng.standard_normal(len(a)); x=low(n,140)*10+band(n,140,700)*1.2; x*=1+.25*np.sin(2*np.pi*11*a); k=int(R*.25); f=np.linspace(0,1,k); x[:k]=x[:k]*f+x[-k:]*(1-f); x=x[:-k]; x=np.append(x,np.zeros(300)); save("roll",x)
# a bomb whistling down, its blast, the force field taking a hit
a=t(3.2); n=rng.standard_normal(len(a)); f=np.cumsum(1500-300*a)/R; save("bomb_fall",(np.sin(2*np.pi*f)*.6+np.sin(4*np.pi*f)*.12+band(n,900,3000)*.6)*np.minimum(a*1.2,1))
a=t(3.6); n=rng.standard_normal(len(a)); save("bomb", low(n,3500)*np.exp(-a*18)*4+low(n,300)*np.exp(-a*2.0)*9+low(n,60)*np.exp(-a*1.1)*24+thump(a,120,26,9,2.4)*4+band(crackle(a,24,.2),300,4500)*2)
a=t(.7); n=rng.standard_normal(len(a)); save("shield", np.sin(2*np.pi*np.cumsum(620*np.exp(-a*5)+210)/R+2.5*np.sin(2*np.pi*97*a))*np.exp(-a*7)+band(n,2500,9000)*np.exp(-a*22)*1.2)
# a visitor, and the noise a big rubber duck makes
a=t(2.6); f=np.cumsum(430+170*np.sin(2*np.pi*3.1*a)+60*np.sin(2*np.pi*.7*a))/R; save("saucer",(np.sin(2*np.pi*f)+.4*np.sin(4*np.pi*f+1.2*np.sin(2*np.pi*6*a)))*np.minimum(a*3,1)*np.minimum((2.6-a)*2,1))
a=t(.55); n=rng.standard_normal(len(a)); f=np.cumsum(np.interp(a,[0,.06,.2,.27,.36,.55],[520,930,840,480,1010,760]))/R; save("quack", np.sign(np.sin(2*np.pi*f))*.35*np.minimum(a*60,1)*np.exp(-np.maximum(a-.3,0)*9)+np.sin(2*np.pi*f)*np.exp(-a*3)+band(n,800,3000)*.25*np.exp(-a*6))
# ---- civilians: a car horn, a balloon bursting
a=t(.55); save("horn",sum(np.sign(np.sin(2*np.pi*q*a))*.35+np.sin(2*np.pi*q*a)+.5*np.sin(4*np.pi*q*a) for q in (415,523))*np.minimum(a*70,1)*np.minimum((.55-a)*18,1))
a=t(2.0); n=rng.standard_normal(len(a)); save("burst",band(n,300,7000)*np.exp(-a*40)*6+band(n,250,1500)*np.minimum(a*20,1)*np.exp(-a*2.2)*(1+.6*np.sin(2*np.pi*(17*a+4*a*a)))*1.6)
# ---- things nobody tells you about
a=t(9.0); x=np.zeros(len(a))
for at,d,f0,f1,v in ((0,3.2,150,92,1),(2.9,1.6,210,330,.7),(4.6,2.6,300,120,.8),(6.6,2.2,95,140,.9)):
    b=np.clip((a-at)/d,0,1); on=np.sin(np.pi*b)**.6*(a>=at)*(a<at+d); f=np.cumsum(f0+(f1-f0)*b**1.4+5*np.sin(2*np.pi*4.2*a))/R
    x+=v*on*(np.sin(2*np.pi*f)+.5*np.sin(4*np.pi*f+.4)+.22*np.sin(6*np.pi*f)+.1*np.sin(10*np.pi*f))
y=x.copy()
for k,g in ((.31,.5),(.53,.4),(.89,.32),(1.37,.22)): q=int(R*k); y[q:]+=g*x[:-q]
save("whale",y*np.minimum((9-a)*1.2,1))
a=t(5.4); save("choir",sum(np.sin(2*np.pi*f*a+1.6*np.sin(2*np.pi*v*a+f))*(.7+.3*np.sin(2*np.pi*v*.7*a+f)) for f,v in ((220,4.1),(233,4.7),(247,3.6),(262,5.2),(277,4.4),(311,3.9),(440,5.0),(466,4.5),(494,4.9)))*np.sin(np.pi*a/5.4)**1.2)
a=t(1.6); n=rng.standard_normal(len(a)); save("echo",np.sin(2*np.pi*np.cumsum(900*np.exp(-a*2.4)+80)/R)*np.exp(-a*2.2)*np.minimum(a*20,1)+band(n,1500,8000)*np.exp(-a*6)*.8)
a=t(1.5); x=np.zeros(len(a))
for i,f in enumerate((523,659,784,1047,1319)): b=np.maximum(a-i*.09,0); x+=(a>=i*.09)*(np.sin(2*np.pi*f*b)+.35*np.sin(6*np.pi*f*b))*np.exp(-b*5)
save("yum",x)
a=t(1.7); n=rng.standard_normal(len(a)); x=np.sign(np.sin(2*np.pi*np.cumsum(120+25*np.sin(2*np.pi*2.2*a)+15*np.sin(2*np.pi*5.1*a))/R)); syl=np.clip(np.sin(2*np.pi*4.6*a)+.35,0,1)*(a>.12)*(a<1.5)
save("radio",(band(x,500+0,1900)*syl*2+band(n,900,3000)*.28)*((a>.02)&(a<1.62))+band(n,900,4000)*((a>1.55)&(a<1.64)))
# ---- things you fly into
a=t(1.1); n=rng.standard_normal(len(a)); save("coral",band(crackle(a,60),700,9000)*np.exp(-a*5)*3+band(n,400,5000)*np.exp(-a*26)*3+low(n,260)*np.exp(-a*9)*9)
a=t(1.3); n=rng.standard_normal(len(a)); save("spores",low(n,900)*np.exp(-a*12)*5+band(n,1500,9000)*np.minimum(a*12,1)*np.exp(-a*4)*1.1+thump(a,210,70,14,7)*1.3)
# ---- the laser: whole numbers of waves, so it loops without a click
a=t(1.0); save("laser",np.sin(2*np.pi*110*a+1.8*np.sin(2*np.pi*220*a))+.6*np.sin(2*np.pi*880*a+2.5*np.sin(2*np.pi*55*a))+.3*np.sin(2*np.pi*1760*a+1.5*np.sin(2*np.pi*13*a))+.22*np.sin(2*np.pi*3520*a)*(1+.6*np.sin(2*np.pi*27*a)),True)
# (the train and the siren are at the end now; this line keeps the random numbers below as they were)
a=t(2.4); n=rng.standard_normal(len(a)); on=lambda t0,d: np.clip((a-t0)*14,0,1)*np.clip((t0+d-a)*7,0,1)
# ---- three more kinds of weapon
a=t(.34); n=rng.standard_normal(len(a)); f=np.cumsum(500+1500*np.minimum(a*6,1))/R; save("gun_swarm",band(n,900,7000)*np.minimum(a*50,1)*np.exp(-a*13)*2.2+np.sin(2*np.pi*f)*np.exp(-a*16)*.5)
a=t(.6); n=rng.standard_normal(len(a)); save("gun_flak",low(n,1100)*np.exp(-a*22)*6+np.sin(2*np.pi*(58*a+10*(1-np.exp(-a*40))))*np.exp(-a*9)*1.6+band(n,1500,6000)*np.exp(-a*60)*2)
a=t(.2); n=rng.standard_normal(len(a)); save("gun_arc",band(crackle(a,70),900,11000)*np.exp(-a*9)*3+np.sign(np.sin(2*np.pi*120*a))*band(n,1500,9000)*np.exp(-a*12)*1.4+np.sin(2*np.pi*118*a)*np.exp(-a*10)*.4)
# ---- a tornado, whose ends cross over so it loops, and an alarm
def ring(x,s):
    q=int(R*s); f=np.linspace(0,1,q); x[:q]=x[:q]*f**.5+x[-q:]*(1-f)**.5; return x[:-q]
a=t(6.0); n=rng.standard_normal(len(a)); k=np.interp(a,np.linspace(0,6,40),rng.uniform(.55,1,40)); save("twister",ring(low(n,110)*k*14+band(n,140,520)*k[::-1]*3.2+band(n,900,3500)*k*.35,1.0),True)
a=t(3.0); f=np.cumsum(np.where((a%.75)<.375,620,466))/R; save("alarm",(np.sign(np.sin(2*np.pi*f))*.35+np.sin(2*np.pi*f)+.4*np.sin(6*np.pi*f))*np.minimum(a*30,1)*np.minimum((3-a)*3,1))
# ---- fights: a round landing, one of them going down, a round going past your ear
a=t(.07); n=rng.standard_normal(len(a)); save("tick",np.sin(2*np.pi*2100*a)*np.exp(-a*90)+band(n,3000,9000)*np.exp(-a*160)*1.2+np.sin(2*np.pi*840*a)*np.exp(-a*70)*.6)
a=t(.5); n=rng.standard_normal(len(a)); save("down",(np.sin(2*np.pi*660*a)+.5*np.sin(2*np.pi*1320*a)+.3*np.sin(2*np.pi*1975*a))*np.exp(-a*9)+np.sin(2*np.pi*np.cumsum(150*np.exp(-a*18)+48)/R)*np.exp(-a*11)*1.8+band(n,2500,9000)*np.exp(-a*70)*1.4)
a=t(.34); n=rng.standard_normal(len(a)); f=np.cumsum(np.interp(a,[0,.12,.34],[2600,1500,620]))/R; e=np.exp(-((a-.1)/.07)**2); save("whizz",(np.sin(2*np.pi*f)*.5+band(n,900,6000)*1.6)*e+band(n,4000,12000)*np.exp(-((a-.06)/.012)**2)*2.5)
# ---- a foot as big as a house comes down, and a gun as long as a town goes off
a=t(3.2); n=rng.standard_normal(len(a)); save("stomp",thump(a,95,27,9,2.6)*3+low(n,190)*np.exp(-a*4)*7+low(n,70)*np.exp(-a*1.5)*12+band(n,300,2600)*np.exp(-a*13)*1.1)
a=t(6.0); n=rng.standard_normal(len(a)); save("hammer",thump(a,210,24,5,1.1)*3+low(n,420)*np.exp(-a*1.6)*7+low(n,80)*np.exp(-a*.7)*15+band(n,900,7000)*np.exp(-a*7)*2+np.sin(2*np.pi*np.cumsum(700*np.exp(-a*1.3)+60)/R)*np.exp(-a*1.4)*.5)
# ---- the world around you. All loops: noise filtered this way already joins at the ends, tones get whole numbers of waves
def whole(f): c=np.cumsum(f)/R; return c*round(c[-1])/c[-1]
def rich(ph,n,fall): return sum(np.sin(2*np.pi*k*ph)/k**fall for k in range(1,n+1))
def horn_box(x,lo,hi,peak): # what a loudspeaker or a brass bell lets through
    q=np.fft.rfftfreq(len(x),1/R)+1e-6; g=1/(1+(lo/q)**4)/(1+(q/hi)**4)*(1+2.2*np.exp(-(np.log(q/peak)/.35)**2)); return np.fft.irfft(np.fft.rfft(x)*g,len(x))
def echoes(x,l): return x+sum(g*np.roll(x,int(R*d)) for d,g in l)
def put(x,at,y): # adds y at a time, going round the end
    i=(int(at*R)+np.arange(len(y)))%len(x); np.add.at(x,i,y)
a=t(5.2); u=a/5.2; f=640+860*np.where(u<.3,np.sin(np.pi/2*np.clip(u/.3,0,1))**1.3,np.cos(np.pi/2*np.clip((u-.3)/.7,0,1))**1.2)
save("siren",echoes(horn_box(rich(whole(f),9,.75),520,3600,1500),((.13,.3),(.29,.18),(.47,.1))),True)
a=t(3.52); f=760+720*(.5-.5*np.cos(2*np.pi*a/.32))**.8
save("siren_2",echoes(horn_box(rich(whole(f),9,.75),520,3600,1500),((.13,.26),(.29,.14))),True)
a=t(11.0); r=np.clip(a/3.4,0,1)**.7*np.clip((10.6-a)/4.2,0,1)**.6; ph=np.cumsum(90+360*r)/R
x=horn_box((rich(ph,7,.9)+.8*rich(ph*1.2,7,.9))*np.clip(r*1.6,0,1),200,2400,700); y=x.copy()
for d,g in ((.34,.4),(.71,.28),(1.2,.18)): q=int(R*d); y[q:]+=g*x[:-q]
save("airraid",y*np.minimum((11-a)*2,1))
a=t(6.2); n=rng.standard_normal(len(a)); x=np.zeros(len(a))
for t0,d in ((.05,1.35),(1.75,.5),(2.6,1.9)):
    b=np.maximum(a-t0,0); on=np.minimum(b*11,1)*np.clip((t0+d-a)*6,0,1); bend=1-.045*np.exp(-b*9)-.02*np.clip((a-t0-d+.18)*5,0,1)
    x+=on*(sum(rich(np.cumsum(f*bend)/R+k*.13,11,.8)*(1+.02*np.sin(2*np.pi*(5+k)*a)) for k,f in enumerate((311.1,370,415.3,493.9,622.3)))+band(n,600,4000)*1.2)
x=horn_box(x,230,3300,900); y=x.copy()
for d,g in ((.19,.32),(.43,.24),(.78,.16),(1.24,.1)): q=int(R*d); y[q:]+=g*low(x,2200)[:-q]
save("train",y)
P=25/62; a=t(P*8); n=rng.standard_normal(len(a)); x=low(n,110)*9+band(n,140,850)*1.5*(1+.35*np.sin(2*np.pi*a/P))+band(n,2500,7000)*.12*(1+np.sin(2*np.pi*a/(P*8)))
x+=.35*np.sin(2*np.pi*round(172*P*8)/(P*8)*a)+.2*np.sin(2*np.pi*round(344*P*8)/(P*8)*a)
for i in range(8): # two axles at each end of every car, over the joints
    for d,g in ((0,1),(.042,.8),(.15,.95),(.192,.75)):
        b=t(.16); m=rng.standard_normal(len(b)); put(x,P*i+d,g*rng.uniform(.8,1.15)*(np.sin(2*np.pi*96*b)*np.exp(-b*34)*2.6+band(m,700,3800)*np.exp(-b*75)*3.2+np.sin(2*np.pi*1730*b)*np.exp(-b*60)*.35))
save("train_run",x,True)
a=t(4.0); n=rng.standard_normal(len(a)); save("jet",low(n,380)*6+band(n,380,2600)*2.1*(1+.12*np.sin(2*np.pi*6*a))+band(n,2600,9000)*.55+.2*np.sin(2*np.pi*2140*a+.8*np.sin(2*np.pi*3*a))+.13*np.sin(2*np.pi*3215*a+.7*np.sin(2*np.pi*5*a)),True)
a=t(2.0); n=rng.standard_normal(len(a)); x=low(n,160)*2.2+band(n,300,2200)*.35
for i in range(44): b=t(.09); put(x,i/22,(1+.3*(i%2)-.25*(i%4==3))*(np.sin(2*np.pi*88*b)*np.exp(-b*38)*.8+band(rng.standard_normal(len(b)),170,1700)*np.exp(-b*50)*4))
for i in range(16): b=t(.05); put(x,i/8+.02,band(rng.standard_normal(len(b)),1400,4500)*np.exp(-b*90)*.8)
save("diesel",x,True)
a=t(2.0); n=rng.standard_normal(len(a)); x=low(n,220)*6+band(n,220,5200)*2.6*(1+.25*np.sin(2*np.pi*31*a))
for i in range(70): b=t(.02); put(x,rng.uniform(0,2),rng.standard_normal(len(b))*np.exp(-b*260)*rng.uniform(.5,2.2))
save("rocket",x,True)
a=t(5.0); n=rng.standard_normal(len(a)); x=low(n,170)*7*(1+.4*np.sin(2*np.pi*.6*a)*np.sin(2*np.pi*1.4*a))+band(n,170,1100)*.8
for i in range(110): b=t(.03); put(x,rng.uniform(0,5),band(rng.standard_normal(len(b)),900,8000)*np.exp(-b*rng.uniform(150,420))*rng.uniform(.3,2.6)*2)
save("fire",x,True)
a=t(12.0); n=rng.standard_normal(len(a)); s=lambda k,p: .5+.5*np.sin(2*np.pi*k*a/12+p); x=low(n,190)*5*(.6+.5*s(3,.4)*s(5,2))+band(n,190,900)*1.5*(.5+.6*s(4,1.1)*s(7,.2))+band(n,900,3500)*.16
for at,f,d in ((1.3,392,.35),(1.75,392,.2),(6.1,466,.5),(9.4,349,.3)): b=t(d); put(x,at,.10*(rich(f*b,6,.9)+rich(f*1.26*b,6,.9))*np.minimum(b*60,1)*np.minimum((d-b)*25,1))
save("city",echoes(low(x,2600),((.21,.2),(.5,.12))),True)
a=t(12.0); n=rng.standard_normal(len(a)); w=lambda k,p: np.clip(np.sin(2*np.pi*k*a/12+p),0,1)**1.5; save("surf",low(n,260)*3.5*(.35+w(2,0)+.6*w(3,2))+band(n,400,5200)*1.7*(.12+w(2,-.45)+.55*w(3,1.5)),True)
a=t(.85); n=rng.standard_normal(len(a)); x=band(n,250,3800)*np.exp(-a*44)*3+low(n,260)*np.exp(-a*15)*7+thump(a,140,58,30,17)*1.6; y=x.copy()
for d,g in ((.12,.3),(.27,.17)): q=int(R*d); y[q:]+=g*low(x,1200)[:-q]
save("gun_them",y)
a=t(6.0); n=rng.standard_normal(len(a)); w=lambda k,p: .5+.5*np.sin(2*np.pi*k*a/6+p) # lightspeed: a deep rush, a choir of engines, and streaks going by
x=low(n,150)*6*(.7+.3*w(3,0))+band(n,150,900)*1.3*(.5+.5*w(4,1))+band(n,1800,7000)*.35*(.3+.7*w(7,2)*w(5,.6))
for k,f in enumerate((55,82.5,110,165,220.5)): x+=.22/(1+.4*k)*np.sin(2*np.pi*round(f*6)/6*a+1.5*np.sin(2*np.pi*(k+1)*a/6))
for i in range(14):
    b=t(.7); m=rng.standard_normal(len(b)); put(x,i*6/14+rng.uniform(0,.2),band(m,500,3800)*np.sin(np.pi*b/.7)**4*rng.uniform(.5,1.3))
save("lightspeed",x,True)
a=t(2.0); n=rng.standard_normal(len(a)); x=low(n,140)*1.6+band(n,900,4200)*.22+.12*np.sin(2*np.pi*430*a)+.07*np.sin(2*np.pi*861*a) # helicopter: heavy blades, a whining engine
for i in range(24):
    b=t(.11); put(x,i/12,(1+.14*(i%2))*(np.sin(2*np.pi*(74*b-90*b*b))*np.exp(-b*30)*3.4+band(rng.standard_normal(len(b)),120,1500)*np.exp(-b*42)*4.2))
save("rotor",x,True)
