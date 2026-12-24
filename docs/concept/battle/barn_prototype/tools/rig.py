# แยกแขนและทำชุด 4 แบบของมู่เฉินจากภาพ 5 ทิศ -> tools/build/*.png
import os,numpy as np
from PIL import Image,ImageDraw,ImageFilter
from scipy import ndimage as N
HERE=os.path.dirname(os.path.abspath(__file__)); OUT=HERE+'/build'; os.makedirs(OUT,exist_ok=True)
X0,X1,Y0,Y1=300,640,10,985; F=.5
im=Image.open(HERE+'/../../../characters/mu_chen_5dir.png').convert('RGB').crop((X0,Y0,X1,Y1)); a=np.asarray(im).astype(float); h,w=a.shape[:2]
wh=a.min(2)>243; l,n=N.label(wh); sz=np.bincount(l.ravel()); bg=np.isin(l,[i for i in range(1,n+1) if sz[i]>35]); 
l,n=N.label(~bg); sz=np.bincount(l.ravel()); sz[0]=0; fg=l==sz.argmax()
lum=a.mean(2); edge=N.binary_dilation(~fg,iterations=2)&fg; alpha=np.where(fg,1.,0.); alpha=np.where(edge,np.clip((250-lum)/150,0,1),alpha)
rgb=a.copy(); rgb[edge]=rgb[edge]*np.clip((250-lum[edge])/150,0,1)[:,None]*.6+20*0+rgb[edge]*0
P=lambda pts:np.asarray((lambda m:(ImageDraw.Draw(m).polygon([((x-X0)*4,(y-Y0)*4) for x,y in pts],fill=255),m)[1])(Image.new('L',(w*4,h*4))).resize((w,h),Image.LANCZOS))/255.
near=P([(347,383),(354,430),(364,480),(365,530),(372,548),(393,558),(416,558),(421,540),(420,508),(404,486),(399,470),(401,400),(401,386)])
far=P([(560,390),(549,396),(556,430),(568,480),(569,555),(582,557),(604,540),(606,518),(599,480),(592,430),(590,388)])
bask=np.maximum(P([(322,180),(352,188),(394,199),(380,207),(367,217),(361,232),(357,255),(352,290),(345,330),(322,338)]),P([(400,388),(412,372),(421,372),(421,400),(400,402)]))
farbg=P([(566,470),(575,470),(577,600),(566,600)])
def out(n,c,al,box=None):
    im=Image.fromarray(np.dstack([c,al*255]).clip(0,255).astype(np.uint8)); im=im.resize((round(w*F),round(h*F)),Image.LANCZOS); im.save(OUT+f'/{n}.png'); return im
out('near',rgb,alpha*near); out('far',rgb,alpha*far)
body=alpha*(1-near)*(1-far)*(1-bask)
# รองพื้นหลังแขนที่ยกออก
u=Image.new('RGBA',(w*2,h*2)); d=ImageDraw.Draw(u); q=[((x-X0)*2,(y-Y0)*2) for x,y in[(405,428),(398,470),(384,552),(430,556),(430,428)]]; d.polygon(q,fill=(44,51,74,255)); d.line(q[:3],fill=(16,14,18,255),width=6)
q2=[((x-X0)*2,(y-Y0)*2) for x,y in[(545,392),(556,470),(573,560),(540,560)]]; d.polygon(q2,fill=(44,51,74,255)); d.line(q2[:3],fill=(16,14,18,255),width=6); u=np.asarray(u.resize((w,h),Image.LANCZOS)).astype(float)
ua=u[...,3]/255; ba=body[...,None]; C=(rgb*ba+u[...,:3]*(1-ba)*ua[...,None])/np.maximum(body+(1-body)*ua,1e-3)[...,None]; AL=body+(1-body)*ua
yy,xx=np.mgrid[:h,:w]; XX,YY=xx+X0,yy+Y0; r,g,b=C[...,0],C[...,1],C[...,2]; L=C.mean(2)
blue=N.gaussian_filter(((b>r+9)&(b>g+3)&(YY>165)&(YY<612)).astype(float),.6)
patch=P([(417,505),(467,511),(468,608),(416,602)])
trou=((abs(r-g)<26)&(L<95)&(YY>585)&(YY<745)&(blue<.4)).astype(float); trou=N.gaussian_filter(trou,.6)
sash=N.gaussian_filter((((r>b+38)&(r<225)&(YY>368)&(YY<575)&(XX>418)&(XX<566))|((r>b+38)&(YY>188)&(YY<395)&((abs(XX-(423+(YY-200)*.12))<26)&(XX>395)|(XX>515)&(YY<300)))).astype(float),.6)*(1-far)
red=N.gaussian_filter(((r>g+45)&(r>b+45)&(YY<215)&(g<90)).astype(float),.6)
def ramp(c,L,lo=22,hi=92): t=np.clip((L-lo)/(hi-lo),0,1.35)[...,None]; return np.array(c)*t+np.array([14,12,18])*(1-np.minimum(t,1))
def mix(C,m,c): return C*(1-m[...,None])+c*m[...,None]
def outfit(n,tunic,tro,sa,rd,plate=None,trim=None):
    D=C.copy()
    if n!='cotton':
        D=mix(D,patch,ramp(tunic,np.full_like(L,64)+ (N.gaussian_filter(L,6)-L.mean())*0)); D=mix(D,blue*(1-patch),ramp(tunic,L)); D=mix(D,trou,ramp(tro,L,20,70)); D=mix(D,sash,ramp(sa,L,30,165)); D=mix(D,red,ramp(rd,L,20,90))
    im=Image.fromarray(np.dstack([D,AL*255]).clip(0,255).astype(np.uint8))
    if plate:
        S=3; o=Image.new('RGBA',(w*S,h*S)); d=ImageDraw.Draw(o); T=lambda x,y:((x-X0)*S,(y-Y0)*S)
        def pl(x0,x1,y0,y1,nx,ny,cv=0,c=plate):
            for j in range(ny):
                for i in range(nx):
                    xa=x0+(x1-x0)*i/nx; xb=x0+(x1-x0)*(i+1)/nx; f=lambda x:cv*((x-(x0+x1)/2)/((x1-x0)/2))**2
                    ya=y0+(y1-y0)*j/ny; yb=ya+(y1-y0)/ny+5; sh=1-.32*abs((i+.5)/nx-.62)*1.6-.05*j/ny
                    q=[T(xa,ya-f(xa)),T(xb,ya-f(xb)),T(xb,yb-4-f(xb)),T((xa+xb)/2,yb-f((xa+xb)/2)),T(xa,yb-4-f(xa))]
                    d.polygon(q,fill=tuple(int(v*sh) for v in c)+(255,)); d.line(q+[q[0]],fill=(20,13,10,255),width=6); d.line([T(xa+2.5,ya+3-f(xa)),T(xb-2.5,ya+3-f(xb))],fill=tuple(min(255,int(v*sh*1.4)) for v in c)+(255,),width=4)
                    cx,cy=T((xa+xb)/2,(ya+yb)/2-3-f((xa+xb)/2)); d.ellipse([cx-4,cy-4,cx+4,cy+4],fill=(214,178,104,255),outline=(20,13,10,255))
        pl(424,554,258,368,6,5,5); pl(422,472,402,560,2,6,0); pl(548,574,402,560,1,6,0)
        m=np.asarray(o.resize((w,h),Image.LANCZOS)).astype(float); m[...,3]*=np.clip(AL,0,1)*(1-np.clip(sash,0,1)*(YY>366)); o=Image.fromarray(m.astype(np.uint8)); im.alpha_composite(o)
        o=Image.new('RGBA',(w*S,h*S)); d=ImageDraw.Draw(o); pl(352,412,206,300,3,4,-14); m=np.asarray(o.resize((w,h),Image.LANCZOS)).astype(float); m[...,3]*=AL; im.alpha_composite(Image.fromarray(m.astype(np.uint8)))
    im.resize((round(w*F),round(h*F)),Image.LANCZOS).save(OUT+f'/body_{n}.png')
outfit('cotton',0,0,0,0)
outfit('sect',(214,208,196),(62,66,82),(160,52,44),(160,52,44))
outfit('leather',(74,92,66),(66,54,44),(112,72,40),(150,60,46),plate=(140,86,50))
outfit('night',(52,48,72),(34,33,44),(92,58,140),(92,58,140))
print(w*F,h*F)
