# Builds 2x2 sheets of exercises that still need a second pose. Run from the repo root.
import os, zipfile, json
from PIL import Image, ImageDraw, ImageFont
P='assets/exercise-photos/'
done={'back-squat','barbell-bicep-curl','deadlift','barbell-shoulder-press'}
holds={'plank','side-plank','wall-sit','dead-hang','hollow-hold','l-sit','wall-handstand-hold','tuck-planche','tuck-front-lever','copenhagen-plank','plate-pinch','farmer-s-carry'}
first='barbell-bench-press lat-pulldown pull-ups barbell-row dumbbell-bench-press dumbbell-shoulder-press dumbbell-curl tricep-pushdown leg-press leg-extension lying-leg-curl dumbbell-lateral-raise push-ups barbell-romanian-deadlift barbell-hip-thrust seated-cable-row barbell-incline-bench-press dumbbell-incline-bench-press dumbbell-hammer-curl face-pull'.split()
names=sorted(x[:-5] for x in os.listdir(P) if x.endswith('.webp'))
todo=[n for n in first if n in names]+[n for n in names if n not in done|holds|set(first)]
font=ImageFont.truetype('assets/fonts/'+sorted(f for f in os.listdir('assets/fonts') if 'inter' in f.lower() and '700' in f)[0],40)
os.makedirs('/home/claude/gif/sheets',exist_ok=True)
sheets={}
for s in range(0,len(todo),4):
    group=todo[s:s+4]; c=Image.new('RGB',(2048,2048),'white'); d=ImageDraw.Draw(c)
    for k,n in enumerate(group):
        x,y=(k%2)*1024,(k//2)*1024
        c.paste(Image.open(P+n+'.webp').convert('RGB').resize((1024,1024),Image.LANCZOS),(x,y))
        d.text((x+24,y+18),n.replace('-',' ').title(),font=font,fill=(90,90,90))
    d.rectangle((1022,0,1025,2048),fill=(150,150,150)); d.rectangle((0,1022,2048,1025),fill=(150,150,150))
    f='sheet-%02d.jpg'%(s//4+1); c.save('/home/claude/gif/sheets/'+f,quality=88); sheets[f]=group
json.dump(sheets,open('art/exercise-anim/sheets.json','w'),indent=1)
with zipfile.ZipFile('/home/claude/gif/Exercise sheets.zip','w') as z:
    for f in sheets: z.write('/home/claude/gif/sheets/'+f,f)
print(len(todo),len(sheets),len(names))
