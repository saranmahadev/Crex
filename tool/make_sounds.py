"""Makes the Crex sound effects from sines and noise. No samples are used.

Run: python3 tool/make_sounds.py
"""
import math, pathlib, random, struct, wave
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sounds"
R = 22050
random.seed(7)

def silence(s): return [0.0]*int(R*s)

def env(n, attack, decay):
    a = max(1, int(R*attack))
    return [min(1, i/a)*math.exp(-(i/R)/decay)*min(1, (n-i)/(R*.008)) for i in range(n)]

def tone(f, dur, decay=.2, partials=((1,1),), glide=1.0, attack=.004):
    n = int(R*dur); e = env(n, attack, decay); out = []; ph = [0.0]*len(partials)
    for i in range(n):
        k = f*(glide**(i/n)); v = 0
        for j,(m,a) in enumerate(partials):
            ph[j] += 2*math.pi*k*m/R; v += a*math.sin(ph[j])
        out.append(v*e[i])
    return out

def noise(dur, decay, bright=.5):
    n = int(R*dur); e = env(n, .001, decay); last = 0; out = []
    for i in range(n):
        x = random.uniform(-1,1); last += bright*(x-last); out.append(last*e[i])
    return out

def mix(*parts):
    """parts: (start_seconds, gain, samples)"""
    n = max(int(R*t)+len(s) for t,g,s in parts); out=[0.0]*n
    for t,g,s in parts:
        o=int(R*t)
        for i,v in enumerate(s): out[o+i]+=g*v
    return out

# The two voices of Crex: a willow knock and a bright bell.
def knock(f=190, size=1.0):
    return mix((0,1.0,tone(f,.16*size,.035*size,((1,1),(2.76,.45),(5.4,.18)))),
               (0,.7,noise(.04,.007,.6)))
BELL=((1,1),(2,.32),(3.01,.14),(4.2,.06))
def bell(f, dur=.45, decay=.14): return tone(f,dur,decay,BELL)
G4,C5,D5,E5,G5,A5,C6,E6,G6 = 392,523.25,587.33,659.25,783.99,880,1046.5,1318.5,1568

S = {
 'bid_you':   mix((0,.9,knock(420,.6)), (.035,.45,bell(C6,.18,.05))),
 'bid_other': knock(300,.6),
 'outbid':    mix((0,.8,bell(A5,.3,.08)), (.13,.8,bell(E5,.45,.12))),
 'tick':      knock(900,.35),
 'time_up':   mix((0,1,knock(150)), (.17,1,knock(130,1.2))),
 'going_1':   knock(210,1.2),
 'going_2':   mix((0,1,knock(210,1.2)), (.26,1,knock(210,1.2))),
 'sold':      mix((0,1.1,knock(160,1.6)), (.02,.5,noise(.09,.02,.9)),
                  (.20,.6,bell(C5,.8,.3)), (.20,.5,bell(E5,.8,.3)), (.20,.5,bell(G5,.8,.3)), (.34,.5,bell(C6,.8,.3))),
 'unsold':    mix((0,.7,knock(120,1.3)), (.16,.55,tone(G4,.45,.16,((1,1),(2,.2)),glide=.75))),
 'you_won':   mix((0,.9,knock(180,1.4)), (.10,.6,bell(C5)), (.22,.6,bell(E5)), (.34,.6,bell(G5)),
                  (.46,.7,bell(C6,1.0,.4)), (.46,.4,bell(E6,1.0,.4)), (.62,.35,bell(G6,.8,.3))),
 'player_up': mix((0,.25,tone(300,.28,.2,glide=3.2,attack=.12)), (.24,.6,bell(G5,.5,.16))),
 'starred':   mix((0,.55,bell(E6,.3,.08)), (.08,.55,bell(G6,.3,.08)), (.16,.6,bell(C6,.6,.2))),
 'rtm':       mix(*[(i*.17,.75,bell(f,.3,.07)) for i,f in enumerate((G5,G5,D5*2))]),
 'announce':  mix((0,.7,bell(D5,.5,.18)), (.18,.7,bell(G5,.7,.25))),
 'pause':     mix((0,.6,bell(G5,.25,.07)), (.11,.6,bell(C5,.4,.12))),
 'resume':    mix((0,.6,bell(C5,.25,.07)), (.11,.6,bell(G5,.4,.12))),
 'refused':   mix((0,.6,tone(150,.12,.09,((1,1),(3,.3)))), (.15,.6,tone(150,.16,.09,((1,1),(3,.3))))),
 'welcome':   mix((0,.6,bell(C5,.3,.1)), (.12,.6,bell(G5,.3,.1)), (.24,.6,bell(C6,.7,.25))),
 'react':     mix((0,.5,knock(700,.5)), (.02,.25,bell(E6,.14,.04))),
}
for name,s in S.items():
    peak=max(abs(v) for v in s)
    level={'tick':.35,'bid_other':.35,'bid_you':.6}.get(name,.8)
    data=b''.join(struct.pack('<h',int(v/peak*level*32767)) for v in s)
    w=wave.open(f'{OUT}/{name}.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes(data); w.close()
    print(f'{name:10} {len(s)/R:.2f}s {len(data)//1024}KB')
