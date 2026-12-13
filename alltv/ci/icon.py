import sys
from PIL import Image, ImageDraw, ImageFilter
S=4096
def grad(w,h,c1,c2,diag=True):
    g=Image.linear_gradient("L").resize((w,h))
    if diag: g=g.rotate(-45,expand=False,fillcolor=128)
    return Image.composite(Image.new("RGB",(w,h),c2),Image.new("RGB",(w,h),c1),g)
bg=grad(S,S,(18,10,52),(4,40,64),diag=False)
glow=Image.new("RGB",(S,S),(0,0,0)); d=ImageDraw.Draw(glow)
d.ellipse([S*0.05,S*0.0,S*0.95,S*0.8],fill=(120,80,255))
d.ellipse([S*0.3,S*0.45,S*1.1,S*1.2],fill=(20,200,230))
glow=glow.filter(ImageFilter.GaussianBlur(S*0.12))
img=Image.blend(bg,glow,0.55)
# remote body shadow
sh=Image.new("L",(S,S),0); ImageDraw.Draw(sh).rounded_rectangle([S*0.31,S*0.16,S*0.69,S*0.95],S*0.12,fill=200)
sh=sh.filter(ImageFilter.GaussianBlur(S*0.03))
img.paste((0,0,10),(int(S*0.0),int(S*0.02)),sh)
# remote body
body=grad(S,S,(250,250,255),(200,205,225),diag=False)
m=Image.new("L",(S,S),0); ImageDraw.Draw(m).rounded_rectangle([S*0.31,S*0.13,S*0.69,S*0.92],S*0.12,fill=255)
img.paste(body,(0,0),m)
d=ImageDraw.Draw(img)
# display
disp=grad(S,S,(10,30,50),(20,15,60),diag=False)
m2=Image.new("L",(S,S),0); ImageDraw.Draw(m2).rounded_rectangle([S*0.35,S*0.18,S*0.65,S*0.33],S*0.035,fill=255)
img.paste(disp,(0,0),m2)
d=ImageDraw.Draw(img)
# volume bars in display
n=9
for i in range(n):
    x=S*0.375+i*S*0.026; h=S*(0.02+i*0.008)
    col=(34,211,238) if i<5 else ((140,92,246) if i<7 else (60,60,90))
    d.rounded_rectangle([x,S*0.305-h,x+S*0.016,S*0.305],S*0.004,fill=col)
# dpad ring
cx,cy,r=S*0.5,S*0.53,S*0.13
ring=Image.new("RGB",(S,S)); 
rg=grad(S,S,(34,211,238),(139,92,246))
m3=Image.new("L",(S,S),0); dd=ImageDraw.Draw(m3); dd.ellipse([cx-r,cy-r,cx+r,cy+r],fill=255); dd.ellipse([cx-r*0.55,cy-r*0.55,cx+r*0.55,cy+r*0.55],fill=0)
img.paste(rg,(0,0),m3)
d=ImageDraw.Draw(img)
d.ellipse([cx-r*0.42,cy-r*0.42,cx+r*0.42,cy+r*0.42],fill=(30,25,70))
# small arrows (triangles) white on ring
a=r*0.78; t=S*0.022
for dx,dy in [(0,-1),(0,1),(-1,0),(1,0)]:
    px,py=cx+dx*a,cy+dy*a
    if dx==0: pts=[(px-t,py-dy*t*0.6*-1*-1),(px+t,py-dy*t*0.6*-1*-1),(px,py+dy*t)]
    else: pts=[(px-dx*t*0.6*-1*-1,py-t),(px-dx*t*0.6*-1*-1,py+t),(px+dx*t,py)]
    d.polygon(pts,fill=(255,255,255))
# lower buttons
for i,(x,y) in enumerate([(0.42,0.75),(0.58,0.75),(0.42,0.835),(0.58,0.835)]):
    d.ellipse([S*x-S*0.03,S*y-S*0.03,S*x+S*0.03,S*y+S*0.03],fill=(60,60,95) if i else (255,70,85))
img=img.resize((1024,1024),Image.LANCZOS)
img.save(sys.argv[1])
