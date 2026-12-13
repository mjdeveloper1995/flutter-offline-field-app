# Builds docs/screenshots/showcase.png and demo.gif from the rendered screens.
# Run from docs/screenshots:  python3 ../../screenshot/compose.py  (needs Pillow)
import sys
from PIL import Image, ImageDraw, ImageFont
import os
F=os.environ.get('FLUTTER_ROOT', os.path.expanduser('~/sdk/flutter'))+'/bin/cache/artifacts/material_fonts/'
def grad(W,H):
    img=Image.new('RGB',(W,H)); d=ImageDraw.Draw(img)
    for x in range(W):
        t=x/W
        c=(int(0x7c+(0xec-0x7c)*t),int(0x3a+(0x48-0x3a)*t),int(0xed+(0x99-0xed)*t))
        d.line([(x,0),(x,H)],fill=c)
    return img
def phone(path,w):
    im=Image.open(path).convert('RGB'); h=int(im.height*w/im.width)
    im=im.resize((w,h),Image.LANCZOS)
    bez=14; fw,fh=w+2*bez,h+2*bez
    frame=Image.new('RGBA',(fw,fh),(0,0,0,0))
    ImageDraw.Draw(frame).rounded_rectangle([0,0,fw-1,fh-1],radius=48,fill=(17,17,24,255))
    mask=Image.new('L',(w,h),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,w-1,h-1],radius=36,fill=255)
    frame.paste(im,(bez,bez),mask)
    return frame
shots=[('01_jobs.png','Today\'s jobs'),('02_checklist_offline.png','Works offline'),('03_sync_queue.png','Outbox & retries'),('04_conflict.png','Conflict review'),('05_jobs_dark_offline.png','Dark mode')]
pw=330
phones=[phone(f,pw) for f,_ in shots]
ph=phones[0]
W=40*2+sum(p.width for p in phones)+20*(len(phones)-1); H=160+ph.height+80
bg=grad(W,H).convert('RGBA'); d=ImageDraw.Draw(bg)
title=ImageFont.truetype(F+'Roboto-Bold.ttf',52); sub=ImageFont.truetype(F+'Roboto-Regular.ttf',26); cap=ImageFont.truetype(F+'Roboto-Medium.ttf',24)
d.text((W/2,60),'FieldLog',font=title,fill='white',anchor='mm')
d.text((W/2,112),'Offline-first Flutter · Riverpod · Drift · hand-written sync engine',font=sub,fill='white',anchor='mm')
x=40
for p,(f,c) in zip(phones,shots):
    bg.alpha_composite(p,(x,160))
    d.text((x+p.width/2,160+p.height+38),c,font=cap,fill='white',anchor='mm')
    x+=p.width+20
bg.convert('RGB').save('showcase.png',optimize=True)
frames=[]
for f in ['01_jobs.png','05_jobs_dark_offline.png','02_checklist_offline.png','03_sync_queue.png','06_network_sheet.png','04_conflict.png']:
    im=Image.open(f).convert('RGB'); im=im.resize((360,int(im.height*360/im.width)),Image.LANCZOS)
    frames.append(im.convert('P',palette=Image.ADAPTIVE,colors=128))
frames[0].save('demo.gif',save_all=True,append_images=frames[1:],duration=1600,loop=0,optimize=True)
print(bg.size)
