"""Original 24 kHz mono cues. Bell, breath, seed impacts and petal-loop textures.
No samples or actor voices. The indexed cue follows the existing runtime event name.
"""
from pathlib import Path
import math, wave, struct, random
ROOT=Path(__file__).resolve().parents[4]/'game-godot/assets/audio'
RATE=24000
specs={
'collectible_v1':{
 'light':(528,.13,1),'heavy':(165,.32,2),'block':(330,.21,1),'ko':(220,.84,3),
 'launch':(247,.45,2),'whiff':(784,.15,0),'select':(660,.57,3),'signature':(440,.65,4),
 'special':(587,.37,2),'super_startup':(294,.81,4),'super_impact':(147,.92,5),'transform':(392,1.0,5),
 'rosamere.form.familiar_rose.in':(440,.65,3),'rosamere.form.first_bloom.in':(554,.93,5),
 'rosamere.form.everlasting_origin.in':(330,1.36,7),
 'rosamere.form.familiar_rose.out':(440,.34,2),'rosamere.form.first_bloom.out':(554,.42,3),
 'rosamere.form.everlasting_origin.out':(330,.63,4)},
'elemental_v1':{
 'block':(659,.18,2),'charge_cancel':(294,.22,2),'charge_loop':(220,2,3),
 'charge_ready':(880,.41,3),'charge_release':(660,.57,4),'charge_start':(330,.42,3),
 'charged_ambience':(165,4,4),'heavy':(220,.30,1),'projectile_dissipate':(988,.33,3),
 'projectile_impact':(370,.26,2),'projectile_launch':(494,.27,2),'projectile_travel':(440,1,3),
 'signature':(277,.61,4),'signature_release':(554,.8,5)}}
def synth(name,f,d,n):
    rng=random.Random('rosamere/'+name)
    count=round(d*RATE);tau=math.tau;out=[];air=0.
    loop=name in ('charged_ambience','charge_loop','projectile_travel')
    reverse=name.endswith('.out') or name in ('ko','charge_cancel')
    for i in range(count):
        t=i/RATE;q=t/d;u=tau*q;air=.79*air+.21*rng.uniform(-1,1)
        if loop:
            value=sum(math.sin(round(d*f*ratio)*u+.32*math.sin((j+1)*u))*
                      (.6+.4*math.cos(2*u+j))/(1+j) for j,ratio in enumerate([.5,1,1.5,2.5][:n]))
        else:
            value=air*math.exp(-10*q)*(2 if n else 4)
            if name in ('heavy','light','block','super_impact','projectile_impact','launch'):
                value+=1.3*math.sin(tau*(78*t+3.2*(1-math.exp(-68*t))))*math.exp(-12*q)
            for j,ratio in enumerate([1,1.5,1.25,2,2.25,2.5,3][:n]):
                s=t-j*.49*d/n
                if s<0:continue
                x=tau*s*f*(1/ratio if reverse else ratio)
                value+=(math.sin(x)+.26*math.sin(2.014*x)+.13*math.sin(3.93*x))*min(1,s*330)*math.exp(-6*s/d)
            value*=min(1,t*1800,(d-t)*53)
        out.append(value)
    gain=(4500 if loop else 21200)/max(map(abs,out))
    return struct.pack('<%dh'%count,*(round(gain*v)for v in out))
if __name__=='__main__':
    for bank,events in specs.items():
        directory=ROOT/bank/'rosamere';directory.mkdir(parents=True,exist_ok=True)
        for name,args in events.items():
            with wave.open(str(directory/(name+'.wav')),'wb') as dst:
                dst.setparams((1,2,RATE,0,'NONE',''));dst.writeframes(synth(name,*args))

