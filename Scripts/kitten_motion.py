"""Bind hierarchy and baked local transforms shared by the app and the model reviewer."""
import numpy as np
from scipy.spatial.transform import Rotation

BONES, ORIGINS, PARENTS = [], [], []
def bone(name, parent, position):
    PARENTS.append(BONES.index(parent) if parent else -1)
    BONES.append(name)
    ORIGINS.append(list(position))

bone("pelvis",None,(0,.68,-.35))
bone("spine","pelvis",(0,.70,-.14))
bone("chest","spine",(0,.73,.24))
bone("neck","chest",(0,.81,.38))
bone("head","neck",(0,1.05,.61))
for s,side in [(-1,"L"),(1,"R")]:
    bone("ear"+side,"head",(s*.182,1.23,.59))
    bone("eye"+side,"head",(s*.147,1.108,.870))
TAIL=[(0,.70,-.59),(.018,.68,-.78),(.044,.71,-.98),(.083,.81,-1.15),
      (.113,.96,-1.25),(.132,1.13,-1.27),(.119,1.27,-1.22)]
for i,p in enumerate(TAIL[:-1]):
    bone("tail"+str(i),"pelvis" if i==0 else "tail"+str(i-1),p)
LEGS={}
for s,side in [(-1,"L"),(1,"R")]:
    for front in [True,False]:
        x=s*(.163 if front else .168)
        yz=[(.705,.345),(.412,.255),(.142,.349),(.069,.371)] if front else [
            (.684,-.394),(.441,-.307),(.274,-.523),(.069,-.487)]
        label=("fore" if front else "hind")+side
        points=LEGS[label]=[(x,y,z) for y,z in yz]
        base="chest" if front else "pelvis"
        if front:
            bone("blade"+side,base,(x*.85,.85,.20))
            base="blade"+side
        for i,p in enumerate(points):
            bone(label+str(i),base if i==0 else label+str(i-1),p)

N=len(BONES)
bind=np.array(ORIGINS)
local=bind.copy()
for i,parent in enumerate(PARENTS):
    if parent>=0:local[i]-=bind[parent]

def tail_angles(motion, phase, link):
    """Local rotations along the tail, from the muscular base to the light tip."""
    t=2*np.pi*phase
    u=link/(len(TAIL)-2)
    lag=t-1.45*u
    if motion in ("gallop","pounce"):
        # Extend behind the haunches; pitch at the root follows the push and
        # the distal links catch up as the forefeet take the weight.
        drive=np.sin(lag-.52)
        return [-.075*u+(.17-.075*u)*drive,
                (.095+.055*u)*np.sin(lag-.93),.065*u*np.cos(lag)]
    if motion in ("walk","trot"):
        swing=.18 if motion=="walk" else .14
        return [-.025*u+.080*np.cos(2*t-.65-1.2*u),
                (swing-.05*u)*np.sin(lag+.60),.085*u*np.sin(lag-.46)]
    if motion in ("groom","eat","computer","play","scratch","talk","scan"):
        # A balancing sweep through the base plus a smaller answering tip curl.
        return [.078*np.sin(lag-.4),(.19-.065*u)*np.sin(lag+.15),
                .10*u*np.sin(2*t-1.9*u)]
    if motion in ("breath","plank","pushUp","squat","stretch","shoulders","yoga"):
        return [-.05*u+.087*np.cos(lag),(.11-.035*u)*np.sin(lag),
                .072*u*np.sin(lag-.77)]
    # A resting cat pauses between sweeps and uncurls the tip last.
    sweep=np.sin(lag+.2)
    return [.06*np.sin(lag-.46),.045+.17*sweep**3,.115*u*np.sin(lag-.9)]


def frame(motion,phase):
    t=phase*2*np.pi
    wave=np.sin(t);pulse=(1-np.cos(t))*.5
    angles=np.zeros((N,3))
    root=np.zeros(3)
    def angle(name,xyz): angles[BONES.index(name)]=xyz
    closed=1.
    angle("neck",[-.028*wave,.055*wave,0])
    angle("earL",[0,-.05*pulse,-.06*pulse])
    feet={name:np.array(points[-1]) for name,points in LEGS.items()}
    wrist_pitch={name:0.0 for name in LEGS}
    pad_pitch=wrist_pitch.copy()
    def ease(start,end):
        u=np.clip((phase-start)/(end-start),0,1)
        return u*u*(3-2*u)
    curl=0.
    root[1]=.006*wave
    if motion=="gallop":
        # Hind pair gathers underneath the pelvis. The two forefeet land later,
        # one slightly ahead of the other, then fold while the spine extends.
        gather=np.cos(t-.40)
        root[:]=[.012*np.sin(t),-.09+.046*np.sin(t-.65),.024*np.sin(t)]
        angle("pelvis",[-.22*gather,.052*wave,.045*wave])
        angle("spine",[.44*gather,-.071*wave,.04*np.sin(t-.45)])
        angle("chest",[-.13*np.sin(t+.78),.055*wave,-.046*wave])
        angle("neck",[-.075*gather,0,.016*wave])
        angle("head",[-.046*np.sin(t-.70),0,0])
        for label,offset in [("hindL",.09),("hindR",0),("foreL",.58),("foreR",.49)]:
            fore=label.startswith("fore")
            step=(phase+offset)%1
            stance=.34 if fore else .37
            stride=3.05*.54
            feet[label][2]+=.032 if fore else .020
            if step<stance:
                feet[label][2]+=stride*(stance*.5-step)
            else:
                u=(step-stance)/(1-stance)
                smooth=u*u*(3-2*u)
                feet[label][2]+=stride*(stance*(smooth-.5)-(1-stance)*u*(1-u)*(1-2*u))
                lift=np.sin(np.pi*u)**2
                feet[label][1]+=(.16 if fore else .21)*lift*(1.20-.4*u)
                wrist_pitch[label]=(.68 if fore else -.67)*lift
                pad_pitch[label]=.34*lift*np.cos(np.pi*u)
    elif motion in ("walk","trot"):
        running=motion=="trot"
        root[:]=[.017*np.sin(t+.45),-.021+(.038 if running else .014)*np.cos(2*t-.22),0]
        angle("pelvis",[.038*np.cos(2*t),.108*wave,.072*np.sin(t+.45)])
        angle("spine",[.12*np.sin(2*t-.32) if running else -.065*np.sin(2*t),-.16*wave,-.115*np.sin(t+.45)])
        angle("chest",[-.046*np.cos(2*t),-.04*np.sin(t-.2),.084*np.sin(t-.25)])
        angle("neck",[.025*np.cos(2*t-.55),-.022*wave,-.017*np.sin(t)])
        # Move weight towards the supporting pads as the opposite shoulder swings.
        # The pad targets below remain in ground space while the body passes over them.
        shift=np.cos(t-1.05)
        root[0]+=(.010 if running else .020)*shift
        angle("head",[-.016*np.cos(2*t-.60),.018*np.sin(t-.2),-.025*shift])
        # Lateral-sequence walk: each hind foot precedes the forefoot on that side.
        offsets=[("foreL",0),("hindL",.54 if running else .22),("foreR",.5),("hindR",.04 if running else .72)]
        for label,offset in offsets:
            step=(phase+offset)%1
            contact=.48 if running else .60
            travel=1.38*.54 if running else .58*.8
            reach=travel*contact
            if step<contact:
                feet[label][2]+=reach*.5-travel*step
            else:
                swing=(step-contact)/(1-contact)
                smooth=swing*swing*(3-2*swing)
                # Same velocity at toe-off and touchdown as the planted foot.
                feet[label][2]+=-reach*.5+reach*smooth-travel*(1-contact)*swing*(1-swing)*(1-2*swing)
                feet[label][1]+=(.13 if running else .085)*np.sin(np.pi*swing)**2
                lift=np.sin(np.pi*swing)**2
                feet[label][0]+=(1 if label.endswith("R") else -1)*(.018 if running else .012)*lift
                wrist_pitch[label]=.32*lift
                pad_pitch[label]=.28*lift*np.cos(np.pi*swing)
            if label.startswith("hind"):
                # Extend the hock at push-off, then draw the heel up as the paw swings.
                toe_off=np.sin(np.pi*np.clip((step-contact+.22)/.40,0,1))**2
                wrist_pitch[label]=.28*toe_off-.13*np.sin(2*np.pi*step)
                if step>=contact:
                    feet[label][1]+=.024*np.sin(np.pi*swing)**2
    elif motion=="scratch":
        # Solve each paw target before skinning. The planted pads never rotate through the rug.
        root[:]=[.012*wave,-.10,.03]
        angle("pelvis",[.035*np.cos(2*t),-.045*wave,.055*wave])
        angle("spine",[-.05+.06*np.cos(2*t),.095*wave,-.105*wave])
        angle("chest",[.22,.07*wave,-.06*wave])
        angle("neck",[.14,0,0]);angle("head",[-.13,.035*wave,0])
        for label in ("hindL","hindR"):
            feet[label][1]+=.006
        for i,label in enumerate(["foreL","foreR"]):
            u=(phase+i*.5)%1
            swing=u>=.54
            f=(u-.54)/.46 if swing else u/.54
            smooth=f*f*(3-2*f)
            feet[label][2]+=.13+.19*(smooth if swing else 1-smooth)
            feet[label][1]+=.012+(.078*np.sin(np.pi*f)**2 if swing else 0)
    elif motion in ("sleep","settle","curl"):
        entering=motion=="settle"
        haunch=ease(.03,.55) if entering else 1
        chest=ease(.24,.76) if entering else 1
        head=ease(.47,.93) if entering else 1
        curl=ease(.27,1) if entering else 1
        # Exhale into the tucked resting pose. Inhaling lifts the sternum
        # away from the pads without driving the folded elbows into the floor.
        breath=0 if entering else pulse
        root[:]=[0,-.325*haunch+.015*chest+.006*breath,.028*chest]
        # The chest stays up as the haunches fold. The chin and lids settle last.
        angle("spine",[-.39*haunch+.45*chest-.049*breath,0,0])
        angle("chest",[.11*chest-.044*breath,.08*chest,.023*breath])
        angle("neck",[.44*head,.37*head,-.12*head])
        angle("head",[.20*head,.30*head,-.16*head])
        closed=1-.965*(ease(.60,.94) if entering else 1)
        if motion=="curl":
            closed=.84
            angle("neck",[.30,.39+.12*pulse,-.08])
            angle("head",[.10,.32+.10*pulse,-.07])
        for label,p in feet.items():
            if label.startswith("hind"):
                tuck=ease(.03,.51) if entering else 1
                p[2]+=.15*tuck
                wrist_pitch[label]=-.58*tuck
            else:
                delay=.12 if label.endswith("R") else 0
                tuck=ease(.28+delay,.70+delay) if entering else 1
                p[2]+=.13*tuck
            if entering: p[1]+=.042*np.sin(np.pi*tuck)**2
    elif motion in ["eat","pushUp","plank","yoga","stretch","breath","shoulders"]:
        if motion=="eat":
            # Sniff between bites, then lower the muzzle into the centre of the saucer.
            sniff=max(0,np.cos(t))**6
            root[1]=-.073
            angle("pelvis",[-.03*sniff,0,.027*wave])
            angle("spine",[.26-.14*sniff,.046*wave,-.043*wave])
            angle("chest",[.21-.065*sniff,0,0])
            angle("neck",[.63+.028*np.sin(2*t)-.14*sniff,0,0])
            angle("head",[.30-.10*sniff,.026*wave,0])
        elif motion=="breath":
            root[1]=-.045+.03*pulse
            angle("spine",[-.10*pulse,0,0])
            angle("chest",[-.13*pulse,0,0]);angle("head",[-.06*pulse,0,0])
        elif motion=="shoulders":
            root[:]=[.022*np.sin(t),-.05+.031*wave,0]
            angle("spine",[.052*wave,.065*np.cos(t),-.09*np.cos(t)])
            angle("chest",[-.10*wave,0,.15*np.cos(t)])
            angle("neck",[.045*wave,0,-.07*np.cos(t)])
        elif motion=="stretch":
            root[1]=-.04-.09*pulse
            angle("spine",[.12+.14*pulse,0,0]);angle("chest",[.06+.20*pulse,0,0])
            angle("neck",[.16,0,0]);angle("head",[-.12,0,0])
            for label,p in feet.items():
                p[2]+=.30 if label.startswith("fore") else -.045
        elif motion=="yoga":
            root[1]=-.07+.055*pulse
            angle("spine",[-.23*pulse,0,0]);angle("chest",[.44*pulse-.10,0,0])
            angle("neck",[.23*pulse,0,0]);angle("head",[.14*pulse-.08,0,0])
        else:
            # Lower, hold, then press back up with all four pads planted.
            depth=(ease(.06,.44)-ease(.56,.92)) if motion=="pushUp" else .62+.025*wave
            root[1]=-.025-.22*depth
            root[2]=.030*depth
            hold=.055*wave if motion=="plank" else 0
            angle("spine",[.035+.14*depth-hold,0,0]);angle("chest",[.09*depth-hold,0,0])
            angle("neck",[.09-.10*depth,0,0])
            for label,p in feet.items():p[2]+=.075 if label.startswith("fore") else -.16
    elif motion in ["computer","think","groom","squat"]:
        root[1]=-.21 if motion!="squat" else -.12-.13*pulse
        angle("spine",[-.29,0,0]);angle("chest",[-.15,0,0])
        angle("neck",[.22,0,0])
        if motion=="squat":
            sit=ease(.06,.43)-ease(.57,.94)
            root[:]=[.006*wave,-.019-.255*sit,-.050*sit]
            angle("spine",[-.31*sit,0,0]);angle("chest",[-.19*sit,0,0])
            angle("neck",[.29*sit,0,0]);angle("head",[.08*sit,0,0])
            for label in feet:
                if label.startswith("hind"): wrist_pitch[label]=-.43*sit
        if motion=="computer":
            angle("spine",[-.29+.044*np.cos(2*t),.105*wave,-.084*wave])
            angle("chest",[-.15+.055*np.cos(2*t),.05*wave,.035*wave])
            angle("neck",[.42,0,0])
            angle("head",[.49+.042*wave,-.035,.024*wave])
            for i,side in enumerate(["L","R"]):
                feet["fore"+side][1:]=[.304+.016*wave*(-1)**i,.59]
        elif motion=="groom":
            wipe=ease(.18,.50)-ease(.58,.93)
            angle("pelvis",[-.028*wipe,.036*wipe,0])
            angle("spine",[-.29+.15*wipe,-.18*wipe,.12*wipe])
            angle("chest",[-.15+.079*wipe,-.10*wipe,.06*wipe])
            feet["foreL"][1:]=[.48+.13*wipe,.60-.045*wipe]
            angle("head",[.37+.12*wipe,-.26-.13*wipe,.10+.10*wipe])
        elif motion=="think":
            angle("spine",[-.29-.067*wave,.115*pulse,.052*wave])
            angle("chest",[-.15-.042*wave,.055*pulse,0])
            angle("head",[-.12,.19,.11])
        for label,p in feet.items():
            if label.startswith("hind") and motion!="squat":p[2]+=.12
    elif motion=="pounce":
        load=ease(0,.10)-ease(.10,.25)
        tuck=ease(.18,.42)-ease(.54,.78)
        reach=ease(.39,.67)-ease(.74,.92)
        land=ease(.73,.86)-ease(.86,1)
        root[:]=[0,-.094*load-.076*land,-.047*load+.036*land]
        angle("pelvis",[-.13*load+.12*reach,0,0])
        angle("spine",[-.25*tuck+.22*reach,-.05*tuck,.045*land])
        angle("chest",[.13*land-.10*reach,0,0])
        angle("neck",[.08*tuck-.095*land,0,0])
        for label,p in feet.items():
            fore=label.startswith("fore")
            p[1]+=(.12*tuck if fore else .20*tuck+.06*reach)
            p[2]+=(.25*reach-.055*tuck if fore else .14*tuck-.20*reach)
            wrist_pitch[label]=(.46*tuck-.23*reach if fore else -.56*tuck+.27*reach)
    elif motion=="play":
        strike=ease(.22,.50)-ease(.51,.89)
        root[:]=[-.040*pulse,-.08-.036*strike,.046*strike]
        feet["foreR"][1:]=[.076+.10*np.sin(np.pi*strike)**2,.38+.34*strike]
        angle("spine",[.12*strike,.18*strike,-.11*strike])
        angle("chest",[.09*strike,.08*strike,-.07*strike])
        angle("head",[.19+.055*strike,.09-.08*strike,0])
    elif motion=="purr":
        root[:]=[.015*pulse,-.020*pulse,0]
        angle("spine",[-.087*pulse,.06*wave,-.088*pulse])
        angle("chest",[-.035*pulse,0,-.04*pulse])
        angle("head",[-.16,.10*wave,-.14*pulse]);closed=.65-.15*pulse
    elif motion=="talk":
        # A short nod with a listening pause between phrases.
        nod=ease(.08,.26)-ease(.28,.49)
        angle("spine",[.11*nod,.067*wave,-.045*wave])
        angle("chest",[.055*nod,.045*wave,0])
        angle("head",[.10*nod-.023*wave,.07*wave,.036*pulse])
        angle("earR",[0,.095*(ease(.43,.60)-ease(.78,.97)),0])
    elif motion=="scan":
        angle("spine",[-.04*pulse,.19*np.sin(t-.28),.055*wave])
        angle("chest",[-.04*pulse,.11*np.sin(t-.12),0])
        angle("head",[-.12,.39*wave,0])
    else:
        # Ears localize the sound first. The eyes/head follow and linger before returning.
        glance=ease(.19,.34)-ease(.61,.83)
        ear_turn=ease(.11,.19)-ease(.59,.78)
        flick=ease(.73,.77)-ease(.77,.84)
        angle("earR",[.032*flick,.34*ear_turn,-.11*flick])
        angle("earL",[-.03*ear_turn,.085*glance,.055*glance])
        angle("spine",[-.054*np.sin(2*t),.142*glance,.047*glance])
        angle("chest",[-.040*np.sin(2*t-.18),.074*glance,-.026*glance])
        angle("neck",[.019*np.sin(2*t),.052*glance,0])
        angle("head",[-.044*glance,.20*glance,.074*glance])
    for i in range(len(TAIL)-1):
        angle("tail"+str(i),np.array(tail_angles(motion,0 if motion=="settle" else phase,i))*(1-curl))
    for side,offset in [("L",0),("R",np.pi)]:
        sweep=.29 if motion=="gallop" else .22 if motion=="trot" else .14 if motion in ("scratch","walk") else .025
        shoulder_phase=t+(offset*.18 if motion=="gallop" else offset)
        angle("blade"+side,[sweep*np.sin(shoulder_phase),0,.025*np.cos(shoulder_phase)])
    # Solve toward room-space pads after the body shifts above the supporting legs.
    rotations=Rotation.from_euler("xyz",angles).as_matrix()
    world=rotations.copy();pos=local.copy();pos[0]+=root
    for i,parent in enumerate(PARENTS):
        if parent>=0:
            pos[i]=pos[parent]+world[parent]@local[i]
            world[i]=world[parent]@rotations[i]
    if curl>0:
        # Aim the links along the outside of the right thigh and forward to the flank.
        # Preserve the bind lengths; only the local bone rotations enter the clip.
        directions=[[.13,-.09,-.10],[.15,-.10,.05],[.079,-.054,.15],
                    [.014,-.012,.18],[-.008,0,.18],[-.018,.011,.14]]
        for k,direction in enumerate(directions):
            i=BONES.index("tail"+str(k))
            parent=world[PARENTS[i]]
            neutral=parent@rotations[i]
            axis=neutral@(np.asarray(TAIL[k+1])-TAIL[k])
            axis/=np.linalg.norm(axis)
            target=np.array(direction)
            if not entering:
                # Keep the heavy base wrapped; lift and release the last links.
                tip=(k/(len(directions)-1))**2
                lift=(1-np.cos(t))*.5
                target+=tip*np.array([.036*wave,.053*lift,.012*wave])
            target/=np.linalg.norm(target)
            cross=np.cross(axis,target)
            sine=np.linalg.norm(cross)
            if sine>1e-8:
                bend=curl*np.arctan2(sine,np.dot(axis,target))
                world[i]=Rotation.from_rotvec(cross*bend/sine).as_matrix()@neutral
                rotations[i]=parent.T@world[i]
    def pitch(v):return np.arctan2(-v[2],-v[1])
    for label,pts in LEGS.items():
        i=BONES.index(label+"0")
        pts=np.array(pts);seg=np.diff(pts,axis=0)
        wrist=Rotation.from_euler("x",wrist_pitch[label]).as_matrix()
        ankle=feet[label]-wrist@seg[2]
        delta=ankle-pos[i]
        limb_plane=Rotation.from_euler("z",np.arctan2(delta[0],-delta[1])).as_matrix()
        delta=limb_plane.T@delta
        a,b=np.linalg.norm(seg[:2],axis=1)
        dist=np.clip(np.linalg.norm(delta[1:]),abs(a-b)+.001,a+b-.001)
        def acos(v):return np.arccos(np.clip(v,-1,1))
        sign=1 if label.startswith("fore") else -1
        ang=pitch(delta)+sign*acos((a*a+dist*dist-b*b)/(2*a*dist))
        lower=pitch(delta)-sign*acos((b*b+dist*dist-a*a)/(2*b*dist))
        absolute=[ang-pitch(seg[0]),lower-pitch(seg[1]),wrist_pitch[label],pad_pitch[label]]
        parent=world[PARENTS[i]]
        for k,value in enumerate(absolute):
            desired=Rotation.from_euler("x",value).as_matrix()
            if k<2: desired=limb_plane@desired
            rotations[i+k]=parent.T@desired
            parent=desired
    quats=Rotation.from_matrix(rotations).as_quat()
    return np.round(np.r_[root,closed,quats.ravel()],6).tolist()


def make_clips():
    periods=dict(pounce=.46,scratch=1.04,idle=6.4,walk=.8,trot=.54,gallop=.54,sleep=4.2,eat=1.25,groom=1.1,computer=1.0,purr=2.2,
                 play=.95,talk=1.3,think=3.8,scan=3.8,squat=2.2,pushUp=2.2,plank=3.2,
                 yoga=3.6,stretch=4.2,curl=4.8,breath=4.0,shoulders=2.8)
    clips={name:dict(seconds=seconds,frames=[frame(name,i/24) for i in range(24)]) for name,seconds in periods.items()}
    clips["sleep"]["entry"]=dict(seconds=1.85,frames=[frame("settle",i/48) for i in range(49)])
    return clips
