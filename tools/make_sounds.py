"""Makes the sounds we could not find free: gun, explosion, tearing metal, stall warning, rewind. Own work."""
import numpy as np, wave, os
R=44100; rng=np.random.default_rng(4)
OUT=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),"assets","sounds")
def low(x,hz):
    f=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(f/(1+(q/hz)**4),len(x))
def band(x,a,b): return low(x,b)-low(x,a)
def save(n,x):
    x=np.tanh(x/np.max(np.abs(x))*1.4)/np.tanh(1.4)*.92; x[-300:]*=np.linspace(1,0,300)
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
