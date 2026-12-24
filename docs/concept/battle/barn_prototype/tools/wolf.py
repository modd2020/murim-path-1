# หมาป่าชั่วคราว (SVG) -> tools/build/wolf.html
import math,os,random
def cr(P,closed=True,t=.5):
    n=len(P);d=f'M{P[0][0]:.1f},{P[0][1]:.1f}'
    for i in range(n if closed else n-1):
        p0,p1,p2,p3=[P[(i+k)%n] if closed else P[max(0,min(n-1,i+k))] for k in(-1,0,1,2)]
        if len(p1)>2 and len(p2)>2 : d+=f'L{p2[0]:.1f},{p2[1]:.1f}';continue
        a=(p1[0]+(p2[0]-p0[0])*t/3,p1[1]+(p2[1]-p0[1])*t/3) if len(p1)<3 else p1; b=(p2[0]-(p3[0]-p1[0])*t/3,p2[1]-(p3[1]-p1[1])*t/3) if len(p2)<3 else p2
        d+=f'C{a[0]:.1f},{a[1]:.1f} {b[0]:.1f},{b[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}'
    return d+('Z' if closed else '')
def fur(P,h,n,seed=1,lean=.9):
    """เส้นขนหยักไปตามแนวจุด P (h=ความสูงขน, ลู่ไปทางท้าย)"""
    r=random.Random(seed);L=[0]
    for a,b in zip(P,P[1:]): L.append(L[-1]+math.dist(a[:2],b[:2]))
    def at(s):
        for i in range(len(P)-1):
            if s<=L[i+1]+1e-6:
                k=(s-L[i])/(L[i+1]-L[i]);return [P[i][j]+(P[i+1][j]-P[i][j])*k for j in(0,1)],math.atan2(P[i+1][1]-P[i][1],P[i+1][0]-P[i][0])
        return list(P[-1][:2]),0
    out=[(*P[0][:2],1)]
    for i in range(n):
        s=L[-1]*(i+.75+r.uniform(-.15,.15))/n;(x,y),a=at(min(s,L[-1]));k=h*r.uniform(.6,1.2);out.append((x+math.sin(a)*k+math.cos(a)*k*lean,y-math.cos(a)*k+math.sin(a)*k*lean,1))
        (x,y),a=at(L[-1]*(i+1)/n);out.append((x,y,1))
    return out
def hexmix(a,b,t):
    f=lambda h:[int(h[i:i+2],16) for i in(1,3,5)];t=max(0,min(1,t));return '#%02x%02x%02x'%tuple(round(x+(y-x)*t) for x,y in zip(f(a),f(b)))
def hairs(top,bot,k,n,L=15,seed=2,sag=.25,bell=1):
    '''เส้นขนเรียวลู่ไปทางหาง: เข้มที่หลัง อ่อนที่ท้อง'''
    r=random.Random(seed);o=[]
    def at(P,t):
        q=t*(len(P)-1);i=min(int(q),len(P)-2);f=q-i;return [P[i][j]+(P[i+1][j]-P[i][j])*f for j in(0,1)]
    bot=bot[::-1]
    for i in range(n):
        v=(i/n)**.9 if 0 else r.random();v=1-v if 0 else v;u=r.uniform(-.04,1);T,B=at(top,max(0,u)),at(bot,max(0,u));T2,B2=at(top,min(1,max(0,u)+.12)),at(bot,min(1,max(0,u)+.12))
        x,y=T[0]+(B[0]-T[0])*v,T[1]+(B[1]-T[1])*v;x2,y2=T2[0]+(B2[0]-T2[0])*v,T2[1]+(B2[1]-T2[1])*v;a=math.atan2(y2-y,x2-x)+sag*r.uniform(.2,1.5);l=L*r.uniform(.6,1.3)
        e=v+r.uniform(-.17,.17);col=hexmix(k['dark'],k['base'],e*2.3) if e<.44 else hexmix(k['base'],k['lite'],(e-.5)*2.2*bell); col=hexmix(col,'#ffffff' if r.random()<.42 else '#0b0a10',r.uniform(0,.24))
        c,q=math.cos(a),math.sin(a);w=r.uniform(.8,1.7);o.append((v*30+x*.02+r.random()*8,f'<path d="M{x+q*w:.1f},{y-c*w:.1f}Q{x+c*l*.6:.1f},{y+q*l*.6-1:.1f} {x+c*l:.1f},{y+q*l+l*.12:.1f}Q{x+c*l*.5-q*w:.1f},{y+q*l*.5+c*w:.1f} {x-q*w:.1f},{y+c*w:.1f}Z" fill="{col}"/>'))
    return ''.join(p for _,p in sorted(o,key=lambda t:-t[0]))
def leg(P,W,paw=1):
    """ขา: แนวกลาง P ความกว้าง W แล้วต่ออุ้งเท้า"""
    l,r=[],[]
    for i,(x,y) in enumerate(P):
        a=P[max(0,i-1)];b=P[min(len(P)-1,i+1)];t=math.atan2(b[1]-a[1],b[0]-a[0]);w=W[i]/2;l.append((x+math.sin(t)*w,y-math.cos(t)*w));r.append((x-math.sin(t)*w,y+math.cos(t)*w))
    return l+r[::-1]
C={'grey':dict(base='#7b8088',dark='#494f5a',lite='#c3bfb4',far='#3d434e',ear='#8d6f68'),'black':dict(base='#4a4c57',dark='#26272f',lite='#9a9ca6',far='#1f2028',ear='#6d4f4d')}
def wolf(pose,c='grey',scar=0,uid='w'):
    k=C[c];I='#12100f';o=[]
    st=f'stroke="{I}" stroke-width="2" stroke-linejoin="round"'
    def shape(d,fill,id,inner=''):
        o.append(f'<clipPath id="{uid}{id}"><path d="{d}"/></clipPath><path d="{d}" fill="{fill}" {st}/><g clip-path="url(#{uid}{id})">{inner}</g><path d="{d}" fill="none" {st}/>')
    p=pose
    for i,(P,W,paw) in enumerate(p['far']):
        shape(cr(leg(P,W)),k['far'],f'f{i}'); x,y,a=paw;o.append(f'<g transform="translate({x},{y}) rotate({a})"><path d="M8,-7C0,-9 -14,-5 -15,2C-15,6 -10,7 -4,7L9,6Z" fill="{k["far"]}" {st}/></g>')
    T=p['tail'];shape(cr(fur(T[0],8,13,3,1.6)+fur(T[1],7,12,4,1.6)),k['dark'],'t',f'<path d="{cr([(x+4,y+7) for x,y in T[0]]+[(x,y+6) for x,y in T[1]])}" fill="{k["base"]}"/>'+hairs(T[0],T[1],k,170,17,7,.1,.5))
    B=p['body'];top=fur(B[0],7,34,5,1.5);bot=fur(B[1],7,26,6,-1.3)
    sh=''.join(f'<path d="M{x},{y}l{r*9:.0f},{4+r*3:.0f}l-3,-6" fill="none" stroke="{I}" stroke-width="1.8" opacity=".55"/>' for x,y,r in p['tuft'])
    saddle=[(x-6,y-14) for x,y in B[0]]+[(x+random.Random(i).uniform(-4,4),y+(26 if i%2 else 15),1) for i,(x,y) in enumerate([B[0][-1]]+[((a[0]+b[0])/2*(1-q)+0+q*(a[0]),(a[1]+b[1])/2*(1-q)+q*a[1]) for a,b in list(zip(B[0],B[0][1:]))[::-1] for q in(0,1)])]
    belly=[(x,y-9-(i%2)*8,1) for i,(x,y) in enumerate([(a[0]*(1-q)+b[0]*q,a[1]*(1-q)+b[1]*q) for a,b in zip(B[1],B[1][1:]) for q in(0,.33,.66)])]+[(B[1][-1][0],B[1][-1][1]+20),(B[1][0][0],B[1][0][1]+20)]
    shape(cr(top+bot),k['base'],'b',f'<path d="{cr(belly)}" fill="{k["lite"]}" opacity=".8"/><path d="{cr(saddle)}" fill="{k["dark"]}"/>'+hairs(B[0],B[1],k,760)+f'<path d="{cr([(x,y-4) for x,y in B[1]]+[(x,y-26) for x,y in B[1][::-1]])}" fill="#12142a" opacity=".22"/>')
    for i,(P,W,paw) in enumerate(p['near']):
        d=cr(leg(P,W));o.append(f'<clipPath id="{uid}n{i}"><path d="{d}"/></clipPath><path d="{d}" fill="{k["base"]}" {st}/>');x0,y0=P[0]
        o.append(f'<g clip-path="url(#{uid}n{i})"><path d="{cr([(x+W[j]*.12,y) for j,(x,y) in enumerate(P)]+[(x+40,y) for x,y in P[::-1]])}" fill="{k["dark"]}" opacity=".6"/>'+hairs([(x-W[j]*.5,y) for j,(x,y) in enumerate(P)],[(x+W[j]*.5,y) for j,(x,y) in enumerate(P)][::-1],dict(dark=k['base'],base=k['base'],lite=k['dark']),90,11,20+i,.1)+'</g>'+f'<clipPath id="{uid}h{i}"><ellipse cx="{x0}" cy="{y0-3}" rx="{W[0]*.7}" ry="{W[0]*.8}"/></clipPath><g clip-path="url(#{uid}h{i})">'+hairs([(x0-W[0]*.6,y0-W[0]*.6),(x0+W[0]*.5,y0-W[0]*.5)],[(x0+W[0]*.4,y0+W[0]*.6),(x0-W[0]*.5,y0+W[0]*.6)],dict(dark=k['dark'],base=k['base'],lite=k['base']),210,16,30+i,.9)+'</g>')
        x,y,a=paw;o.append(f'<g transform="translate({x},{y}) rotate({a})"><path d="M8,-8C0,-10 -15,-6 -17,2C-17,7 -11,8 -4,8L9,7Z" fill="{k["base"]}" {st}/><path d="M-11,1l1,6M-4,0l1,7" stroke="{I}" stroke-width="2" fill="none"/></g>')
    x,y,a,s=p['head']; h=[]
    ruff=fur([(20,-34),(42,-32),(60,-12),(60,16),(46,40),(18,46)],11,19,8,.8)+[(-2,20),(0,-20)]
    h.append(f'<path d="{cr(ruff)}" fill="{k["base"]}" {st}/><path d="{cr(fur([(20,-30),(40,-24),(50,-8)],7,4,9,.4)+[(30,0),(10,-10)])}" fill="{k["dark"]}"/><path d="{cr(fur([(48,14),(36,28),(16,34)],7,4,9,.4)+[(4,20),(20,8)])}" fill="{k["lite"]}"/>'+hairs([(14,-30),(40,-28),(66,-20)],[(56,46),(34,40),(6,40)],k,210,17,40,.35))
    h.append(f'<path d="M22,-28L33,-49L42,-24Z" fill="{k["far"]}" {st}/>')                                   # หูไกล
    if p['jaw']: h.append(f'<g transform="rotate({-p["jaw"]},6,10)"><path d="M10,6L-34,9C-41,11 -40,17 -34,19L-6,25L16,26Z" fill="{k["lite"]}" {st}/></g><path d="M12,2L-36,4L{-36+p["jaw"]*.35},{8+p["jaw"]*.62}L8,16Z" fill="#6d1f26"/><path d="M6,12C-8,{8+p["jaw"]*.2} -20,{8+p["jaw"]*.35} -28,{8+p["jaw"]*.45}L-10,{14+p["jaw"]*.25}Z" fill="#c4545c"/>'+f'<g transform="rotate({-p["jaw"]},6,10)"><path d="M-33,9l3,-9l4,9zM-22,9l2,-5l3,5zM-14,9l2,-5l3,5z" fill="#fff8e6" stroke="{I}" stroke-width="1.2"/></g>')
    h.append(f'<path d="M34,16C22,22 10,14 2,7L-34,6C-46,6 -50,-2 -45,-8L-16,-15C-10,-26 4,-33 20,-32C36,-30 44,-8 34,16Z" fill="{k["base"]}" {st}/>')
    h.append(f'<path d="M20,-31C4,-32 -9,-25 -15,-15L-40,-8L-14,-9C-2,-14 14,-10 24,-6C34,-12 32,-28 20,-31Z" fill="{k["dark"]}"/><path d="M-44,4C-30,-4 -8,-3 4,2C14,6 26,6 33,16C22,21 11,14 2,7L-34,6Z" fill="{k["lite"]}"/>')
    h.append(hairs([(16,-30),(34,-30),(58,-22)],[(52,34),(34,28),(14,10)],k,150,17,44,.3))
    h.append(hairs([(-12,-17),(6,-29),(26,-28)],[(33,12),(16,4),(-8,-4)],dict(k,lite=hexmix(k['base'],k['lite'],.75)),110,8,50,.3)+hairs([(-2,-2),(14,2),(30,6)],[(28,15),(14,12),(2,6)],dict(dark=k['lite'],base=k['lite'],lite=k['base']),40,8,51,.3))
    h.append(f'<path d="M-46,-8C-52,-7 -52,0 -45,1L-38,-4Z" fill="{I}"/><path d="M-37,6l3,11l5,-11zM-24,6l2,6l3,-6zM-16,6l2,6l3,-6z" fill="#fff8e6" stroke="{I}" stroke-width="1.2"/><path d="M-30,-6l5,-5M-24,-5l5,-5M-18,-4l4,-5" stroke="{I}" stroke-width="1.8" fill="none"/>')
    h.append(f'<path d="M-9,-11L10,-14L4,-6L-4,-6Z" fill="#ffc53a" stroke="{I}" stroke-width="2"/><circle cx="-1" cy="-9.5" r="2.2" fill="{I}"/><path d="M-13,-12L13,-18" stroke="{I}" stroke-width="4" stroke-linecap="round"/>')
    if scar: h.append('<path d="M-6,-26L4,2M-5,-16l7,-3M-1,-4l6,-3" stroke="#e8b9a8" stroke-width="3" fill="none"/>')
    h.append(f'<path d="M3,-27C3,-38 7,-46 11,-51C18,-44 24,-36 25,-26C18,-20 9,-20 3,-27Z" fill="{k["dark"]}" {st}/><path d="M8,-29C8,-36 10,-41 12,-44C16,-39 19,-34 19,-28Z" fill="{k["ear"]}"/>')
    o.append(f'<g transform="translate({x},{y}) rotate({a}) scale({s})">'+''.join(h)+'</g>')
    return ''.join(o)
STAND=dict(far=[([(118,118),(112,150),(114,180)],[26,14,11],(110,186,0)),([(232,112),(222,140),(234,162),(228,182)],[36,18,12,11],(224,187,0))],
 tail=([(248,82),(276,92),(296,122),(302,156)],[(302,156),(280,146),(262,118),(246,104)]),
 body=([(92,62),(120,54),(160,64),(206,68),(246,78),(262,104)],[(262,104),(244,126),(206,122),(164,132),(124,142),(94,122),(84,90)]),
 tuft=[(130,100,1),(150,92,1.2),(176,104,1),(200,96,1.1),(140,118,.9),(222,100,1)],
 near=[([(136,112),(138,146),(134,172),(134,190)],[42,20,13,12],(130,196,0)),([(246,108),(246,136),(260,162),(254,190)],[46,28,14,12],(250,196,0))],head=(78,78,-4,1.0),jaw=17)
PROWL=dict(far=[([(118,126),(92,146),(82,168)],[26,15,11],(76,173,0)),([(236,112),(240,142),(262,160),(262,178)],[36,18,12,11],(258,183,0))],
 tail=([(256,88),(286,92),(314,112),(330,136)],[(330,136),(300,128),(274,116),(252,108)]),
 body=([(94,94),(122,74),(150,72),(204,82),(248,82),(266,104)],[(266,104),(248,124),(206,126),(164,140),(126,150),(100,140),(84,116)]),
 tuft=[(134,112,1),(156,106,1.2),(180,116,1),(206,108,1.1),(144,128,.9)],
 near=[([(134,122),(150,148),(140,172),(142,188)],[42,21,13,12],(138,194,0)),([(248,110),(230,140),(240,166),(228,188)],[46,28,14,12],(224,194,0))],head=(76,120,8,1.0),jaw=13)
LEAP=dict(far=[([(110,96),(74,104),(46,96)],[28,16,12],(38,96,14)),([(238,140),(272,150),(296,172),(318,176)],[38,20,12,11],(324,184,-120))],
 tail=([(252,112),(284,110),(316,120),(340,112)],[(340,112),(318,138),(284,132),(252,134)]),
 body=([(100,44),(126,42),(164,56),(210,80),(248,104),(264,134)],[(264,134),(240,150),(200,136),(160,126),(124,120),(98,100),(88,70)]),
 tuft=[(134,82,1),(156,86,1.2),(182,104,1),(206,112,1.1),(142,100,.9)],
 near=[([(122,102),(92,128),(60,134)],[42,21,13],(50,134,8)),([(248,138),(262,170),(290,188),(308,206)],[46,28,14,12],(312,214,-118))],head=(84,58,-8,1.0),jaw=30)
if __name__=='__main__':
    import subprocess
    P=[('leap',LEAP,'grey',0),('prowl',PROWL,'grey',0),('stand',STAND,'grey',0),('bstand',STAND,'black',1),('bleap',LEAP,'black',1),('bprowl',PROWL,'black',1)]
    OUT=os.path.dirname(os.path.abspath(__file__))+'/build'; os.makedirs(OUT,exist_ok=True)
    open(OUT+'/wolf.html','w').write('<body style="margin:0;background:'+'transparent">'+''.join(f'<svg id="{n}" style="position:absolute;left:{i%3*380}px;top:{i//3*250}px" width="380" height="250" viewBox="0 -10 380 250">{wolf(q,c,z,uid=n)}</svg>' for i,(n,q,c,z) in enumerate(P)))
