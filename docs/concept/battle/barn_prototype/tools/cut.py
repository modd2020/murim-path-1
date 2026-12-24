# ตัดภาพ Gemini (พื้นชมพู) เป็นแผ่นสไปรต์ของหน้าทดลอง -> ../*.webp + frames.js
import json,os,numpy as np
from PIL import Image,ImageDraw
from scipy import ndimage as N
H=os.path.dirname(os.path.abspath(__file__)); G=H+'/../../../generated/'
# ไฟล์: (จำนวนท่า, ความสูงท่าแรกในภาพต้นฉบับ (px ไม่นับอาวุธ), ความสูงที่ต้องการในสนาม)
F={'mu_chen_wood_sword':(4,553,168),'mu_chen_sabre':(4,578,168),'mu_chen_sword':(4,533,168),'mu_chen_staff':(4,570,168),'mu_chen_spear':(4,527,168),'mu_chen_bow':(4,585,168),'mu_chen_sect':(4,535,168),'mu_chen_leather':(4,531,168),'da_niu_fight':(4,551,182),'wolf_grey':(3,359,118),'wolf_leader':(3,356,158),
'mu_chen_staff_react':(5,470,168),'wolf_grey_react':(3,359,118),'wolf_leader_react':(3,356,158),
'da_niu_react':(5,425,182),'mu_chen_staff_back':(4,555,168)}
# ปลายอาวุธที่ทับตัวข้างๆ: (ลำดับท่าเจ้าของ, ท่าที่โดนทับ, กรอบอาวุธในภาพต้นฉบับ)
OVER={'mu_chen_wood_sword':[(2,3,[(1030,445),(1050,455),(1100,481),(1159,511),(1161,516),(1146,521),(1130,520),(1030,465)])],
'mu_chen_staff':[(2,3,[(1040,448),(1145,541),(1149,548),(1145,557),(1137,558),(1040,468)])],
'mu_chen_spear':[(0,1,[(344,504),(358,498),(413,551),(344,522)]),(2,3,[(1062,429),(1086,428),(1152,471),(1075,454),(1062,441)])]}
# เส้นแบ่งระหว่างท่าที่วาดติดกัน (พิกัดในภาพต้นฉบับ)
CUT={'mu_chen_staff_react':[[(1036,572),(1020,577),(1014,582),(1010,588),(985,594)]]}
OUT={}
for f,(n,src,dst) in F.items():
    im=Image.open(G+f+'.png').convert('RGB'); im=im if im.width==1344 else im.resize((1344,756),Image.LANCZOS)   # พิกัดทั้งหมดอิงภาพกว้าง 1344
    a=np.asarray(im).astype(float); M=np.median(a[:20].reshape(-1,3),0)
    m=np.minimum(a[...,0],a[...,2])-a[...,1]; al=1-m/(min(M[0],M[2])-M[1]); al=np.clip((al-.08)/.84,0,1)
    c=np.clip((a-(1-al)[...,None]*M)/np.maximum(al,.05)[...,None],0,255)
    
    ov=[]
    for a0,b0,pg in OVER.get(f,[]):
        t=Image.new('L',al.shape[::-1]); ImageDraw.Draw(t).polygon(pg,fill=1); ov.append((a0,b0,np.asarray(t)>0))
    fg=al>.4
    for _,_,t in ov: fg=fg&~N.binary_dilation(t,iterations=4)
    cut=Image.new('L',al.shape[::-1])
    for pg in CUT.get(f,[]): ImageDraw.Draw(cut).line(pg,fill=1,width=7)
    fg&=np.asarray(cut)==0
    l,k=N.label(N.binary_dilation(fg,iterations=2)); sz=np.bincount(l.ravel()); sz[0]=0; big=sorted(np.argsort(sz)[-n:],key=lambda i:N.center_of_mass(l==i)[1])
    D=np.stack([N.distance_transform_edt(l!=b) for b in big])   # ของที่วางแยกจากตัว เช่น กระบองที่หล่น
    for q in np.where(sz>800)[0]:
        if q not in big: Y,X=np.where(l==q); l[l==q]=big[D[:,Y,X].min(1).argmin()]
    for a0,b0,t in ov:   # ขาท่อนล่างที่หลุดจากตัวเพราะอาวุธคั่น
        for q in np.unique(l[N.binary_dilation(t,iterations=8)]):
            if q and q not in big: l[l==q]=big[b0]
    D=np.stack([N.distance_transform_edt(l!=b) for b in big]); own=D.argmin(0); near=D.min(0)
    s=dst/src*2; ims=[]; fr=[]; x=0
    for i,b in enumerate(big):
        k2=al*((own==i)&(near<14)); C=c
        for a0,b0,t in ov:
            if i==a0: k2=np.where(t,al,k2)
            if i==b0:   # เติมส่วนที่อาวุธบังไว้ด้วยสีของพิกเซลใกล้สุด
                g=N.binary_dilation(t,iterations=4); k2=np.where(g,0,k2); Y,X=np.ogrid[-22:23,-22:23]
                hole=N.binary_closing(np.pad(k2>.5,30),Y*Y+X*X<=22*22)[30:-30,30:-30]&g
                q=N.distance_transform_edt(k2<.95,return_distances=False,return_indices=True); C=np.where(hole[...,None],c[q[0],q[1]],c); k2=np.where(hole,1,k2)
        ys,xs=np.where(k2>.1); y0,y1,x0,x1=ys.min()-2,ys.max()+3,xs.min()-2,xs.max()+3
        body=l==b; by=np.where(body.any(1))[0]; H0=by.max()-by.min(); ax=N.center_of_mass(body[int(by.min()+H0*.5):int(by.min()+H0*.8)])[1] if 'wolf' not in f else (np.where(body)[1].min()+np.where(body)[1].max())/2
        p=np.dstack([C*(k2>0)[...,None],k2*255])[y0:y1,x0:x1].astype(np.uint8); w,h=round((x1-x0)*s),round((y1-y0)*s)
        # ย่อแบบ premultiplied กันขอบสีเพี้ยน
        q=p.astype(float); q[...,:3]*=q[...,3:]/255; q=np.asarray(Image.fromarray(q.astype(np.uint8)).resize((w,h),Image.LANCZOS)).astype(float); q[...,:3]=np.clip(q[...,:3]*255/np.maximum(q[...,3:],1),0,255)
        ims.append(Image.fromarray(q.astype(np.uint8))); fr.append([x,w,h,round((ax-x0)*s),round(h-src*s*.045)]); x+=w+4
    A=Image.new('RGBA',(x,max(i.height for i in ims)))
    for i,r in zip(ims,fr): A.paste(i,(r[0],0))
    A.save(f'{H}/../{f}.webp',quality=90,method=6); OUT[f]=fr; print(f,A.size,sz[big].tolist())
# เอฟเฟกต์ 6 ช่อง (3x2): ความกว้างในสนาม ภาพใหญ่ 2 เท่า
FX=[]; x=0; ims=[]; a=np.asarray(Image.open(G+'fx_common.png').convert('RGB').resize((1344,756),Image.LANCZOS)).astype(float); M=np.median(a[:20].reshape(-1,3),0)
al=1-(np.minimum(a[...,0],a[...,2])-a[...,1])/(min(M[0],M[2])-M[1]); al=np.clip((al-.1)/.8,0,1); c=np.clip((a-(1-al)[...,None]*M)/np.maximum(al,.05)[...,None],0,255)
for n,W in enumerate((150,96,150,130,130,96)):
    X,Y=n%3*448,n//3*378; k=al[Y:Y+378,X:X+448]; ys,xs=np.where(k>.15); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1
    p=np.dstack([c[Y+y0:Y+y1,X+x0:X+x1]*(k[y0:y1,x0:x1]>0)[...,None],k[y0:y1,x0:x1]*255]).astype(np.uint8); w=W*2; h=round((y1-y0)*w/(x1-x0))
    ims.append(Image.fromarray(p).convert('RGBa').resize((w,h),Image.LANCZOS).convert('RGBA')); FX.append([x,w,h]); x+=w+4
A=Image.new('RGBA',(x,max(i.height for i in ims)))
for i,q in zip(ims,FX): A.paste(i,(q[0],0))
A.save(H+'/../fx.webp',quality=90,method=6)
open(H+'/../frames.js','w').write('// สร้างโดย tools/cut.py: [x, กว้าง, สูง, จุดเท้า x, จุดเท้า y] ภาพใหญ่ 2 เท่าของสนาม\nconst FR='+json.dumps(OUT)+';\n// เอฟเฟกต์: [x, กว้าง, สูง] 0 รอยเหวี่ยง 1 โดนตี 2 โดนตีแรง 3 ซัดฝุ่น 4 ฝุ่นพื้น 5 รอยกัด\nconst FXF='+json.dumps(FX)+';\n')
