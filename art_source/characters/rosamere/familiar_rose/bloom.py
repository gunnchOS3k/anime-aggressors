"""Rosamere | atelier file. Blender 4.0 --background --factory-startup --python bloom.py
X across stage, -Y towards camera. All lengths in the medium collectible's rig space.
Familiar Rose folds a spiral around the left ear. At first light the spiral opens
into a constellation. Origin turns it inside out, becoming the petals behind her.
"""
import json, math, os, sys
from pathlib import Path
from math import sin, cos, pi, sqrt, exp
import bpy
from mathutils import Vector as V
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
GAME=ROOT/'game-godot'
sys.path.insert(0,str(ROOT/'tools/v1_closure'))
import build_collectibles as roster
variants=['female','male']
forms=['BASE','FIRST_BLOOM','EVERLASTING_ORIGIN']
faces=['battle_intent','attack_effort','pain','shock','fear','grief','determination','victory','defeat','cinematic_closeup']
# Painted vertical colour ramps. Each strip has a dark edge and a core of light.
ramps=dict(
 skin='9C4950 D67560 F9AF82 FFDAB1', blush='AB4051 ED7065 FA8B79 FFA483',
 plum='250E30 421339 672047 992657', ink='140F26 1D0E28 34122F 431338',
 hair='70103E BA175A EF427B FF91AD', petal='97103E D5205A F94B81 FFA5C0',
 silk='D8426E F477A2 F4A7C3 FFE6F1', ivory='AD586B F8B5B9 FFE6F1 FFF4E6',
 gold='A94028 F29532 FFDA69 FFF0A8', rose='640637 941044 E52057 FF5D79',
 iris='FFB636 E04153 8C1647 261339', light='FFE6F1 FFF6D6 FFFFFF FFFFFF',
 shade='551135 801040 C12E5C E04C73', midnight='261335 391542 551452 981D5C',
 seed='FF8CAA FFD0E4 FFE6F1 FFFFD2')
def paint():
    w,h=32*len(ramps),128
    tex=bpy.data.images.new('Dawn brocade',width=w,height=h,alpha=False)
    px=[]
    stops=[[[int(c[i:i+2],16)/255 for i in (0,2,4)] for c in col.split()] for col in ramps.values()]
    for y in range(h):
        k=2.999*y/(h-1); j=int(k); t=k-j
        for row in stops:
            for x in range(32):
                s=(x-15.5)/16
                f=1-.17*abs(s)**3+.092*exp(-((s+.32)/.14)**2)
                px.extend([min(1,(a*(1-t)+b*t)*f) for a,b in zip(row[j],row[j+1])]+[1])
    tex.pixels[:]=px
    tex.filepath_raw=str(HERE/'DawnBrocade.png');tex.file_format='PNG';tex.save();tex.pack()
    mat=bpy.data.materials.new('Rosamere • dawn brocade')
    mat.use_nodes=True
    tree=mat.node_tree; bs=tree.nodes.get('Principled BSDF')
    im=tree.nodes.new('ShaderNodeTexImage');im.image=tex
    tree.links.new(im.outputs['Color'],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.68
    # A small amount of self-light keeps the facial lines legible in dark stages.
    tree.links.new(im.outputs['Color'],bs.inputs['Emission Color'])
    bs.inputs['Emission Strength'].default_value=.21
    return mat

def weight(bone,point):
    if isinstance(bone,str):return {bone:1}
    a,b,z,r=bone
    t=max(0,min(1,.5+(point[2]-z)/(2*r)))
    return {a:t,b:1-t}
class Cloth:
    def __init__(self):
        self.xyz=[];self.quads=[];self.uv=[];self.weights=[];self.regions=[]
    def rows(self,sections,mat,bone,feature='',lo=.07,hi=.96):
        # Cross-section order around tangent, outward winding. Poles are single
        # vertices so the tip closes without coincident zero-area triangles.
        first=len(self.xyz);N=len(sections[0])
        for k,ring in enumerate(sections):
            base=len(self.xyz);v=k/(len(sections)-1)
            for i,p in enumerate(ring):
                self.xyz.append(tuple(p));self.regions.append(feature)
                self.uv.append(((list(ramps).index(mat)+.5+.39*sin(2*pi*i/N))/len(ramps),lo+(hi-lo)*v))
                self.weights.append(weight(bone,p))
                if k:
                    a=base+i;b=base+(i+1)%N
                    self.quads.append([a-N,b-N,b,a])
        for start,sign in [(first,-1),(base,1)]:
            center=sum((V(p) for p in self.xyz[start:start+N]),V())/N
            mid=len(self.xyz);self.xyz.append(tuple(center));self.uv.append(self.uv[start])
            self.weights.append(weight(bone,center));self.regions.append(feature)
            for i in range(N):self.quads.append([mid,start+i,start+(i+sign)%N])
    def bake(self,title,express=False):
        m=bpy.data.meshes.new(title);m.from_pydata(self.xyz,[],self.quads);m.update()
        assert not m.validate(),title
        obj=bpy.data.objects.new(title,m);bpy.context.collection.objects.link(obj)
        obj.parent=roster.ARM;obj.data.materials.append(dye)
        uv=m.uv_layers.new(name='Brocade')
        for loop in m.loops:uv.data[loop.index].uv=self.uv[loop.vertex_index]
        for p in m.polygons:p.use_smooth=True
        for i,links in enumerate(self.weights):
            for name,q in links.items():
                if q>0:(obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)).add([i],q,'REPLACE')
        obj.modifiers.new('Soft binding','ARMATURE').object=roster.ARM
        if express:
            obj.shape_key_add(name='Basis')
            for expr,params in zip(faces,[
              (-.012,.023,.82,.001,-.009),(-.017,.02,.69,.019,-.013),(-.017,-.007,.13,.009,-.026),
              (.036,0,1.12,.023,-.012),(.021,-.021,1.02,.012,-.025),(.003,-.022,.41,.002,-.022),
              (-.012,.014,.87,.002,-.003),(.012,0,.17,.02,.008),(-.008,-.018,.29,.002,-.02),(.007,-.004,.95,.001,.008)]):
                key=obj.shape_key_add(name=expr)
                lift,tilt,wide,gap,curl=params
                for i,(x,y,z) in enumerate(self.xyz):
                    r=self.regions[i];u=(abs(x)-.127)/.085
                    if r=='brow':z+=lift+tilt*u
                    if r=='eye':
                        z=1.086+(z-1.086)*wide
                        if wide<.45:z+=.016*(1-u*u)*(1 if expr=='victory' else -1)
                    if r=='lip':
                        z+=curl*(x/.048)**2+gap*max(-1,min(1,(z-.977-.009*(x/.048)**2)/.006))
                    key.data[i].co=(x,y,z)
        roster.PARTS.append(obj)

def lathe(prof,c,b='Head',n=24,**kw):
    sections=[]
    for row in prof:
        z,w,d,*offset=row;x,y=(offset+[0,0])[:2]
        sections.append([(x+w*sin(i*2*pi/n),y-d*cos(i*2*pi/n),z)for i in range(n)])
    cloth.rows(sections,c,b,**kw)
def oval(p,r,c,b='Head',n=12,h=8,**kw):
    x,y,z=p;u,v,w=r
    lathe([(z+w*sin(a),u*cos(a),v*cos(a),x,y)for a in [-1.52+3.04*i/h for i in range(h+1)]],c,b,n,**kw)
def stroke(path,width,c,b='Head',thick=1,n=8,axis=(0,-1,0),**kw):
    points=list(map(V,path));sections=[];prev=None
    for i,p in enumerate(points):
        tan=(points[min(i+1,len(path)-1)]-points[max(0,i-1)]).normalized()
        right=tan.cross(V(axis))
        if right.length<.03:right=tan.cross(V((1,0,0)))
        right.normalize()
        if prev is not None and right.dot(prev)<0:right.negate()
        prev=right;up=tan.cross(right)
        w=width[i] if isinstance(width,list) else width
        sections.append([p+w*(cos(2*pi*k/n)*right+thick*sin(2*pi*k/n)*up) for k in range(n)])
    cloth.rows(sections,c,b,**kw)
def leaf(path,w,c,b='Head',deep=.32,axis=(0,-1,0)):
    stroke(path,[w*(.035+.965*sin(pi*i/(len(path)-1))**.67)for i in range(len(path))],c,b,deep,10,axis)
def arc(p,q,r,count=10):
    return [tuple((1-t)**2*a+2*t*(1-t)*b+t*t*c for a,b,c in zip(p,q,r))for t in [i/count for i in range(count+1)]]
def star(p,r,c,b='Head'):
    x,y,z=p
    lathe([(z+r*t,r*w,r*d,x,y) for t,w,d in [(-1,.02,.02),(-.21,.23,.18),(0,.76,.29),(.21,.23,.18),(1,.02,.02)]],c,b,8)
def rosette(p,r,b='Head'):
    x,y,z=p
    for j in range(7):
        a=j*2.4;u=sin(a);v=cos(a);s=r*(1-j*.093)
        leaf(arc((x+.05*r*u,y-r*.17,z+.05*r*v),(x+s*u*.78-s*v*.52,y-r*.56,z+s*v*.78+s*u*.52),(x+u*s,y+.02*s,z+v*s),6),
          s*.43,['shade','rose','petal','hair','silk','rose','silk'][j],b,.53)
    star((x,y-r*.61,z),r*.4,'gold',b)

def head():
    # Narrow chin, softly squared cheeks and broad temple.
    lathe([(.858,.04,.056,0,-.04),(.885,.133,.154,0,-.033),(.946,.229,.219,0,-.021),
     (1.019,.284,.259,0,-.009),(1.116,.307,.274),(1.22,.309,.266),(1.32,.28,.241),(1.42,.166,.15),(1.46,.044,.04)],'skin',n=40,lo=.23)
    for s in [-1,1]:
        oval((s*.284,-.012,1.05),(.057,.048,.075),'skin')
        oval((s*.299,-.054,1.048),(.023,.012,.04),'blush')
        star((s*.323,-.075,.972),.046,'gold')
        for i in range(3):
            x=.175+i*.013
            stroke([(s*(x-.004),-.225+i*.011,1.006),(s*(x+.003),-.226+i*.011,1.019)],.0038,'blush')
    oval((0,-.261,1.029),(.014,.012,.009),'skin',lo=.42)
    star((0,-.274,1.226),.027,'gold')
def face():
    for s in [-1,1]:
        def eye(x,y,z,r,c,**kw):oval((x*s,y,z),r,c,n=18,h=10,feature='eye',**kw)
        eye(.125,-.242,1.088,(.085,.037,.086 if girl else .076),'ink')
        eye(.123,-.249,1.082,(.082,.036,.078 if girl else .068),'light')
        eye(.119,-.274,1.084,(.060,.022,.074 if girl else .064),'iris')
        eye(.116,-.291,1.099,(.034,.009,.052 if girl else .043),'ink')
        eye(.104,-.303,1.128,(.016,.006,.019),'light')
        eye(.138,-.298,1.049,(.009,.004,.009),'seed')
        stroke(arc((s*.054,-.271,1.128),(s*.128,-.297,1.205 if girl else 1.174),(s*.224,-.228,1.148),8),
               [.004,.007,.011,.012,.013,.014,.014,.009,.001],'ink',feature='eye')
        stroke(arc((s*.055,-.279,1.188),(s*.127,-.262,1.231 if girl else 1.207),(s*.196,-.222,1.20),6),
               [.004,.010,.011,.011,.008,.006,.001] if girl else [.006,.014,.017,.017,.013,.008,.002],'plum',feature='brow')
    stroke(arc((-.048,-.258,.986),(0,-.271,.968),(.048,-.258,.986),10),
           [.002,.004,.005,.006,.007,.007,.007,.006,.005,.004,.002],'plum',feature='lip')

def coiffure():
    # Crown flows around the parting into swept petals and a single curl.
    lathe([(.85,.12,.08,0,.17),(.97,.29,.20,0,.127),(1.1,.345,.237,0,.092),
       (1.24,.354,.291,0,.052),(1.36,.323,.316,0,.016),(1.48,.232,.246),(1.53,.10,.118)],'hair' if girl else 'shade',n=32)
    for s in [-1,1]:
        for i in range(3):
            x=s*(.247+.028*i)
            path=arc((s*.046,-.10+i*.15,1.50),(s*(.46+i*.023),-.21+i*.17,1.46),
                     (s*(.258+.075*i),-.178+.175*i,1.008+.025*i if girl else 1.035+.065*i),12)
            leaf(path,.094,'hair' if i==0 else 'rose',deep=.93)
        if girl:
            for i in range(3):
                path=arc((s*.23,.18-i*.07,1.34),(s*(.68-.09*i),.33,.99-.18*i),
                        (s*(.302+.085*i),.25,.36+.132*i),14)
                leaf(path,.132-i*.011,['shade','hair','petal'][i],deep=.83)
                leaf([(x,y-.063,z+.021)for x,y,z in path],.022,'silk')
        else:
            for i in range(4):
                leaf(arc((s*.09,.11,1.33-i*.064),(s*.36,.25,1.43-i*.122),
                    (s*(.43-i*.046),.18,1.40-i*.141)),.09,'rose',deep=.8)
    fore=[((-.085,-.135,1.489),(.038,-.409,1.465),(.263,-.222,1.156),.127),
        ((-.019,-.159,1.49),(-.205,-.355,1.426),(-.282,-.202,1.114),.116),
        ((-.097,-.183,1.462),(-.09,-.402,1.32),(.026,-.285,1.213),.086)] if girl else [
        ((.146,-.147,1.42),(-.058,-.407,1.584),(-.288,-.227,1.212),.146),
        ((.053,-.187,1.45),(.241,-.34,1.411),(.265,-.228,1.159),.098),
        ((.115,-.219,1.42),(.078,-.412,1.311),(-.068,-.295,1.196),.082)]
    for a,d,e,r in fore:
        path=arc(a,d,e,14)
        leaf(path,r,'hair',deep=.72)
        leaf([(x,y-.71*r,z+.013)for x,y,z in path[4:11]],r*.121,'silk')
    leaf(arc((0,0,1.51),(-.08 if girl else .13,.015,1.67),(-.196 if girl else .225,.035,1.582)),.044,'petal',deep=.72)
    rosette((-.276,-.219,1.313),.136 if girl else .095)
    for j in range(2):
        leaf(arc((-.28,-.20,1.33),(-.394,-.213,1.36),(-.373-j*.078,-.19,1.513-j*.10)),.038,'gold')
    if level:
        for i in range(-2,3):
            x=i*.086
            leaf(arc((x,-.216,1.436-.75*x*x),(x*1.28,-.20,1.563),(x*1.55,-.176,1.7-abs(x)*.84)),.046,'gold')
            star((x*1.55,-.185,1.716-abs(x)*.84),.036,'seed')
        star((0,-.259,1.534),.074,'rose')

def costume():
    bust=('Chest','Spine',.624,.064)
    lathe([(.4,.139,.105),(.492,.151,.112),(.551,.116,.087),(.62,.136,.109),
           (.704,.19 if girl else .211,.125),(.746,.164,.09),(.805,.077,.064)],'plum' if level<2 else 'ivory',bust)
    lathe([(.735,.076,.072),(.905,.083,.075)],'skin','Neck')
    lathe([(.512,.137,.119),(.53,.137,.114),(.564,.132,.11)],'gold','Spine')
    lathe([(.523,.142,.123),(.542,.139,.117),(.551,.137,.116)],'rose','Spine')
    for i in range(10 if girl else 6):
        a=2*pi*i/10+(0 if girl else pi*.5)
        s=sin(a);t=-cos(a);d=.18+.064*t
        leaf(arc((.105*s,.11*t,.555),(.211*s,.164*t,.477),(.24*s,.202*t,.479-d)),
                .090 if girl else .076,('silk' if i%2 else 'petal') if level<2 else 'ivory','Hips',.28,(s,t,0))
    for s,side in [(-1,'L'),(1,'R')]:
        arm='UpperArm_'+side;fore='LowerArm_'+side;hand='Hand_'+side
        leg='UpperLeg_'+side;shin='LowerLeg_'+side;foot='Foot_'+side
        stroke([(.10*s,0,.445),(.12*s,0,.351),(.13*s,0,.273),(.14*s,0,.091)],
            [.082,.079,.063,.057],'midnight',(leg,shin,.27,.06),n=14)
        x=.14*s
        lathe([(.048,.062,.068,x,0),(.135,.066,.066,x,0),(.229,.08,.073,x,0),(.253,.081,.081,x,0)],'rose',shin,16)
        lathe([(.218,.084,.081,x,0),(.236,.088,.084,x,0)],'gold',shin,16)
        lathe([(.021,.081,.133,x,-.047),(.049,.088,.149,x,-.049),(.091,.081,.135,x,-.044),(.126,.057,.074,x,-.02)],'plum',foot,16)
        lathe([(.012,.081,.139,x,-.048),(.035,.09,.15,x,-.049)],'gold',foot,16)
        star((x,-.08,.213),.047,'ivory',shin)
        leaf(arc((x,-.161,.058),(x,-.157,.114),(x,-.077,.117)),.06,'petal',foot,.25,(0,0,1))
        stroke([(.166*s,0,.736),(.23*s,0,.683),(.29*s,0,.56),(.32*s,-.04,.431)],
               [.074,.068,.054,.044],'plum',(arm,fore,.56,.063),n=12)
        oval((s*.224,0,.685),(.09,.087,.098),'petal' if girl else 'shade',arm)
        stroke([(.288*s,0,.56),(.307*s,-.014,.498),(.32*s,-.044,.432)],
               [.068,.076,.058],'silk' if level!=2 else 'ivory',fore,n=14)
        stroke([(.315*s,-.036,.437),(.321*s,-.043,.414)],.069,'gold',fore,n=14)
        oval((s*.326,-.059,.389),(.049,.059,.05),'skin',hand)
        for j in range(4):
            xx=s*(.298+j*.019)
            stroke([(xx,-.09,.397),(xx,-.102,.357),(xx-s*.017,-.096,.336+.005*abs(j-1))],[.014,.015,.009],'skin',hand)
        oval((.286*s,-.085,.388),(.023,.035,.023),'skin',hand)
        leaf(arc((s*.157,-.084,.739),(s*.084,-.156,.667),(0,-.115,.571)),.042,'silk','Chest')
        stroke(arc((s*.157,-.101,.739),(s*.084,-.179,.667),(0,-.125,.571)),.008,'gold','Chest')
    # Cascading half cape on one shoulder, seams follow a curved grain.
    for j in range(4+level):
        path=arc((-.102,.034,.77),(-.41-j*.037,.23,.74),(-.342-j*.051,.20,.221+j*.075))
        leaf(path,.111,'rose' if j%2 else 'petal','Chest')
        leaf([(x,y-.038,z)for x,y,z in path],.012,'gold','Chest')
    rosette((-.177,-.133,.727),.095,'Chest')
    star((0,-.141,.548),.05,'gold','Spine')

def orrery():
    # Halo is on an independent deform bone. Radial corolla outside the veil.
    if level==2:
        for j in range(13):
            a=2*pi*j/13;u=sin(a);v=cos(a)
            p=arc((u*.14,.426,1.08+.15*v),(.6*u-.15*v,.54,1.08+.62*v+.15*u),(.805*u,.393,1.08+.805*v))
            leaf(p,.136,'silk' if j%2 else 'petal','Corona',.28)
            leaf([(x,y-.044,z)for x,y,z in p],.021,'gold','Corona')
        for s in (-1,1):
            leaf(arc((s*.2,.274,1.4),(s*.735,.31,.725),(s*.315,.34,.063)),.148,'ivory','Chest')
    if level:
        for r in [.579,.619] if level==2 else [.548]:
            stroke([(r*sin(i*pi/36),.331,1.125+r*cos(i*pi/36))for i in range(73)],.009,'gold','Corona',n=6)
    for j in range([3,7,11][level]):
        a=j*2.4+.69;r=[.45,.548,.621][level]
        x=r*sin(a);z=1.125+r*cos(a)
        if level==0:x,z=[(.398,1.29),(.47,1.186),(-.424,.94)][j]
        star((x,.016,z),.047 if j%2 else .073,'gold','Corona')
        star((x,-.009,z),.026,'ivory','Corona')

def animate():
    from mathutils import Euler
    rig=roster.ARM;rig.animation_data_create()
    rig.data.bones['Corona'].use_deform=True
    joints=rig.pose.bones
    axes={b.name:b.bone.matrix_local.to_quaternion() for b in joints}
    def pose(name,pitch=0,roll=0,twist=0):
        q=axes[name]
        joints[name].rotation_quaternion=q.inverted() @ Euler((pitch,roll,twist)).to_quaternion() @ q
    data=json.loads((GAME/'data/moves/rosamere.json').read_text())
    moves={m['move_id']:m for m in data['moves']}
    clips=json.loads((GAME/'data/fighters/rosamere_animations.json').read_text())['clips']
    aliases=dict(neutral_special_projectile='bloom_seed',side_special='petal_constellation',
                 up_special_recovery='first_dawn',down_special='gentle_reversal',first_permission='the_first_permission')
    for name in clips+['victory','defeat','charged_idle','taunt']:
        key=aliases.get(name,name);m=moves.get(key)
        action=bpy.data.actions.new(name);action.use_fake_user=True;rig.animation_data.action=action
        if m and m["startup_frames"]>0:
            start=m['startup_frames'];active=m['active_frames'];end=start+active+m['recovery_frames']
            beats=[(0,0),(max(1,int(start*.62)),-.32),(start,1),(start+active,.85),(int(.5*(start+active+end)),.27),(end,0)]
        else:
            length={'walk':42,'run':26,'dash':18,'idle':120,'land':20,'hurt_light':15}.get(key,60)
            beats=[(round(i*length/8),sin(pi*i/8)) for i in range(9)]
        for frame,a in beats:
            for joint in joints:
                joint.rotation_mode='QUATERNION';joint.rotation_quaternion=(1,0,0,0)
            phase=2*pi*frame/max(1,beats[-1][0]);swing=sin(phase);breathe=.046*swing
            pitch=roll=twist=lift=0.;arms=[.21+breathe,.21-breathe];openings=[.03,.10]
            strides=[0,0];knees=[.05,.05];bend=[.23,.32]
            if key in ('walk','run','dash'):
                strength={'walk':.39,'run':.77,'dash':1.0}[key];q=swing*strength
                pitch=-strength*.36;strides=[q,-q];arms=[-q,q];bend=[strength*.71]*2
                knees=[max(0,t*1.3) for t in strides];twist=.24*q;lift=.029*strength*(1-cos(phase*2))
                if key=='dash':arms=[-.75*a,-.44*a];pitch=-.56*a
            elif key in ('jump','up_special_recovery','first_dawn','fall','land','launched','ko'):
                if key=='land':lift=-.087*a;pitch=-.39*a;knees=[.81*a]*2;strides=[-.49*a]*2
                else:
                    openings=[1.1*a,2.6*a if key=='first_dawn' else 1.57*a]
                    strides=[-.73*a,.28*a];knees=[1.14*a,.48*a];pitch=a*(.55 if key in ('launched','ko') else -.21)
            elif key in ('hurt_light','hurt_heavy','defeat','shield','gentle_reversal','quiet_embrace','grab'):
                pitch=(.51 if key.startswith('hurt') else -.27)*a;twist=-.25*a
                arms=[a,a];bend=[.34+.73*a,.25+.78*a];openings=[-.25*a,-.33*a]
                if key=='defeat':lift=-.07*a;arms=[-.18*a]*2;bend=[0,0]
            elif key in ('aura_charge','charged_idle','first_permission','the_first_permission','mythic_everything_again',
                        'victory','taunt','aura_burst','a_world_in_bloom','before_there_was_time','origination_script'):
                n=['aura_charge','charged_idle','the_first_permission','mythic_everything_again','victory','taunt',
                   'aura_burst','a_world_in_bloom','before_there_was_time','origination_script'].index(key)
                pitch=.18*a;openings=[a*(.86+.142*n),a*(2.3-.147*n)];twist=.26*swing
                arms=[.25+.22*swing,.21-.22*swing];lift=.013*a
            elif m and m["startup_frames"]>0:
                # Draw the striking hand to the heart, open through the elbow,
                # finish on a curved wrist. Place the leading foot in counterpoise.
                left=key in ('jab_2','back_air','throw_back','petal_constellation')
                lead=int(not left);level_y=1 if 'up' in key else -1 if 'down' in key else 0
                force=1.24 if key in ('heavy_attack','jab_finisher','dash_attack') else 1.
                twist=(.5 if left else -.5)*a*force;pitch=(-.18+.24*level_y)*a*force
                arms[lead]=.13+(1.25+.56*level_y)*a;arms[1-lead]=.22-.51*a
                openings[lead]=(.34+(.42 if key=='petal_constellation' else 0))*a
                bend[lead]=.6-.57*a;strides[lead]=-.31*a;strides[1-lead]=.23*a;knees[lead]=.32*a
                if 'air' in key:knees[1-lead]=.85*a
                if key in ('bloom_seed','petal_constellation'):openings[1-lead]=1.48*a
            pose('Spine',.44*pitch,roll,.42*twist)
            pose('Chest',.56*pitch+breathe*.42,roll,.58*twist)
            pose('Head',-.38*pitch+breathe*.62,.048*cos(phase),-.59*twist)
            pose('Corona',0,.22*swing+(.38*a if m else 0),0)
            for i,s in enumerate(['L','R']):
                sign=1 if i==0 else -1
                pose('UpperArm_'+s,-arms[i],sign*openings[i],sign*.13)
                pose('LowerArm_'+s,-bend[i],-sign*.14,sign*.06)
                pose('Hand_'+s,.11*sin(phase-.47),sign*(.14+.23*a))
                pose('UpperLeg_'+s,strides[i]);pose('LowerLeg_'+s,knees[i]);pose('Foot_'+s,-.48*(knees[i]+strides[i]))
            joints['Hips'].location=axes['Hips'].inverted()@V((0,0,lift+.005*swing))
            joints['Hips'].keyframe_insert(data_path='location',frame=frame)
            for b in joints:
                if b.name not in ('Root','Neck','Hips') and not b.name.startswith(('Toes','Shoulder')):
                    b.keyframe_insert(data_path='rotation_quaternion',frame=frame)
        rig.animation_data.action=None
    rig.animation_data.action=bpy.data.actions['idle']
    bpy.context.scene.frame_set(0)
def build(variant,form):
    global girl,level,dye,cloth
    girl=variant=='female';level=forms.index(form)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps=60;bpy.context.scene.frame_start=0;bpy.context.scene.frame_end=120
    roster.PARTS.clear();roster.skeleton(1)
    arm=roster.ARM;arm.name='Rosamere';arm['manifestation']=form if level else 'FAMILIAR_ROSE'
    bpy.ops.object.mode_set(mode='EDIT')
    bs=arm.data.edit_bones;b=bs.new('Corona');b.head=(0,.33,1.125);b.tail=(0,.33,1.42);b.parent=bs['Root']
    bpy.ops.object.mode_set(mode='OBJECT')
    dye=paint()
    for fn,label in [(head,'Cheeks'),(face,'Expression'),(coiffure,'Spiral'),(costume,'FirstLight'),(orrery,'Heavens')]:
        cloth=Cloth();fn();cloth.bake(label,fn==face)
    animate()
    path=GAME/'assets/characters/collectible_v1/rosamere'/variant/(form+'.glb')
    path.parent.mkdir(parents=True,exist_ok=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(variant+'_'+form+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_skins=True,
        export_animations=True,export_animation_mode='ACTIONS',export_force_sampling=False,
        export_morph=True,export_morph_normal=False,export_yup=True)
    print('ATELIER',path,len(bpy.data.actions),flush=True)
if __name__=='__main__':
    for variant in variants:
        for form in forms:
            build(variant,form)

