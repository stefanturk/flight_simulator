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
