import json,subprocess,sys,os,glob,re,time
from concurrent.futures import ThreadPoolExecutor
from PIL import Image,ImageDraw
H=os.path.expanduser('~/.cache/k16-icons/');os.chdir(H)
D={r['name']:r['draw'] for r in json.load(open('icons.json'))}
D={k.removeprefix('glyph.'):v for k,v in D.items()}
g=lambda s:s.split()
SHEETS={'S1':g('car btr wheel gas brake park beam horn cam port exit closed gauge vest bag fix money shop lamp house wall ladder eye people crouch prone stand net map shield torch radio bullet1 reload aim bipod'),
'S2':g('warning up down left right pause mouse click clickR check wait cloud dawn dusk moon holeShut bones post stronger feint rank1 rank2 rank3 rank4 edge ao shadow bump far tree puddle rays blur pixels sound rest'),
'S3':g('tur_sg tur_mg tur_mk semi burst mode kpvt pkt map.you map.way map.wayFar map.flats quest.mark aim.turret aim.siege aim.sector nav.next nav.pick wall.a wall.b wall.c wall.d p.shield p.triangle p.circle p.square p.rhombus p.round tyre seat lone.lamp lone.tick lone.dot lone.warn lone.cross lone.star')}
X={'wall.a':'straight wall of tan sandbags, front view','wall.b':'corner of a tan sandbag wall, two sides','wall.c':'low wall of tan sandbags, two rows','wall.d':'high tan sandbag wall with a square gap in the upper middle','p.shield':'EMPTY plate, white and light grey only: heraldic shield','p.triangle':'EMPTY plate, white and light grey only: triangle, point up','p.circle':'EMPTY plate, white and light grey only: circle','p.square':'EMPTY plate, white and light grey only: square with cut corners','p.rhombus':'EMPTY plate, white and light grey only: square on its point','p.round':'EMPTY plate, white and light grey only: round button with a raised bright rim','tyre':'one car tyre seen from straight above, an upright dark rubber rectangle with tread','seat':'one brown car seat seen from straight above, its front up','lone.lamp':'small red lamp that is on','lone.tick':'dark round button with a white tick','lone.dot':'light brass ring, empty inside','lone.warn':'small white triangle with a black exclamation mark','lone.cross':'big red X of two crossed strokes','lone.star':'small red star','kpvt':'heavy gun barrel with its receiver, muzzle at the right, a part of a vehicle model','pkt':'thin gun barrel with its receiver, muzzle at the right, a part of a vehicle model','warning':'big exclamation mark on a yellow triangular plate','wall':'short wall of sandbags','house':'grey five-storey Soviet panel block of flats with some warm windows','semi':'ONE brass cartridge (single shot)','burst':'THREE brass cartridges side by side (burst)','mode':'belt of FIVE or more brass cartridges in a slanted row (automatic)','rest':'rifle barrel that lies on a window sill','reload':'one round arrow in brass colour, as a turn sign, nothing inside','eye':'one open human eye','gas':'accelerator pedal of a car, seen from the front','net':'four signal bars, rising','left':'plain thick arrow to the left, cream','right':'plain thick arrow to the right, cream','up':'plain thick arrow up, cream','down':'plain thick arrow down, cream','rank1':'one brass chevron','rank2':'two brass chevrons, one above the other','rank3':'three brass chevrons, one above the other','rank4':'four brass chevrons, one above the other','stronger':'two thick red chevrons pointing up','brake':'red warning lamp: circle with an exclamation mark and brackets','park':'red warning lamp: circle with the letter P and brackets','clickR':'computer mouse, RIGHT button lit orange','click':'computer mouse, LEFT button lit orange','mouse':'computer mouse, the wheel lit orange','check':'thick green tick','map.you':'arrow head pointing straight UP, red with a white rim','map.wayFar':'arrow head pointing to the RIGHT, brass','aim.turret':'arrow head pointing straight UP, cream with black rim','aim.siege':'plain triangle pointing straight UP, red','aim.sector':'arrow head pointing straight UP, yellow','nav.next':'thin chevron pointing right, brass','nav.pick':'solid triangle pointing right, brass','quest.mark':'brass rhombus','map.flats':'small brass plate with a lit window','bones':'two crossed bones','feint':'theatre mask','edge':'staircase of pixels that becomes a smooth slope','ao':'dark corner of a room','far':'three trees, each one smaller and simpler','pixels':'old television with coarse pixels on the screen','panel':'grey electrical panel with a lightning sign','beam':'headlight of a car with its light beam to the right','torch':'pocket flashlight with its beam to the right'}
ANIM={
'A1':[(c,w,'he talks: mouth closed, a little open, open, wide open, open, a little open') for c,w in (('cmd_dispatcher','bust of a pale zombie dispatcher with a headset and microphone'),('cmd_stationmaster','bust of a pale zombie stationmaster with a red railway cap'),('cmd_forester','bust of a pale zombie forester in a green hood, fir twigs on it'),('cmd_foreman','bust of a pale zombie foreman with an orange helmet, a spade on his shoulder'))]+[('skull','human skull, front view, cold bone colour','eyes dark, faint red, red, bright red, red, faint red'),('flag','red flag on a pole that stands in sandbags','it waves, a loop')],
'A3':[('flame','metal nozzle at the left with a jet of fire to the right','6 shapes of the jet, a loop'),('fire2','front of a car with flames above it','6 shapes of the flames, a loop'),('flare','hand that holds up a red signal flare','6 shapes of the red sparks, a loop'),('gr2','upright brown cardboard tube','grey smoke rises from its top, 6 steps of a loop'),('boom','explosion as in an old video game','spark, small fireball, big fireball, biggest fireball, dark smoke with fire, thin smoke'),('fire','rifle muzzle at the left','no flash, small flash, big flash, bullet with a trail to the right, bullet farther to the right, smoke')],
'A4':[('window','soldier climbs out through a window frame to the right','6 steps: behind the sill, hand on the sill, leg over it, half out, jump, lands outside'),('back','round brass arrow with a small standing soldier inside','the arrow turns by 60 degrees each frame, the soldier stands still'),('peekL','soldier at a brick corner; the wall is at the RIGHT of the picture','6 steps: hidden behind it, only the helmet, leans a little, more, fully leaned out to the LEFT, the same'),('lungs','pair of pink lungs with windpipe','6 steps of a breath: small, larger, larger, largest, smaller, smaller'),('lean','open car door window seen from the side, a soldier inside','6 steps: sits inside, head at the window, head out, shoulders out, leaned far out, the same'),('nest','heap of earth with three dark burrows','pairs of red eyes in the burrows: none, left, left and middle, middle, right, none')],
'A5':[('door','brown flat door in its frame','6 steps from shut to fully open'),('gate','rusty garage gate with two leaves in a grey brick front','6 steps from shut to fully open, dark inside'),('hatch','steel hatch in the floor','6 steps from shut to fully open, a ladder in the hole'),('curtain','window with Soviet curtains on a rail, night outside','6 steps from open at the sides to closed'),('panel','grey Soviet electrical panel with a lightning sign','no spark, small spark, big spark, small spark, no spark, tiny spark'),('hole','hole in the ground with a rim of earth, a grey hand comes out','nothing, fingers, hand, forearm, hand, fingers')],
'A6':[('clear','warm sun with rays','rays long and short in turn, a loop'),('sun','sun behind a small cloud','the cloud moves a little, a loop'),('drizzle','grey cloud with a few drops','drops fall, a loop'),('rain','dark cloud with heavy slanted rain','rain falls, a loop'),('fog','three banks of pale fog','they drift sideways, a loop'),('snow','grey cloud with snow flakes','they fall, a loop')],
'A7':[('water','three blue waves with light crests','they move, a loop'),('grass','tuft of high grass','it sways in the wind, a loop'),('march','three zombies walk to the right, side view','6 poses of a walk cycle'),('glow','street lamp with a warm halo made of hard pixels','halo small, larger, large, largest, large, larger'),('roadblock','striped red and white road block with one orange lamp','lamp off, off, half, bright, bright, half'),('timer','brass stopwatch with a red hand','the hand turns by 60 degrees each frame')]}
STYLE='''Style: pseudo 8-bit pixel art exactly like style.png (the main menu of the game): visible clean square pixels, low red sun from the right, cold blue shade, muted olive, brown, cream and brass colours, one dark outline pixel round each object.
Pixel grid: each cell is a sprite of only 32 x 32 big square pixels. Few details, bold silhouettes: they are shown very small. No anti-aliasing, no blur, no glow haze.
Fill: each object takes about 85 % of its cell, centred, and never touches the border of its cell.
Background: genuinely transparent. No grid lines, no frames round the cells, no text, no labels, no shadows on the ground.'''
def ref(names,out):
    im=Image.new('RGB',(1024,1024),(110,115,112))
    for i,n in enumerate(names):
        f=f'i/{n}.webp' if os.path.exists(f'i/{n}.webp') else f'i/glyph.{n}.webp'
        if not (os.path.exists(f)): continue
        im.paste(Image.open(f).convert('RGB').resize((160,160)),(i%6*170+5,i//6*170+5))
    im.save(out)
def prompt(k):
    if k in SHEETS:
        ns=SHEETS[k];ref(ns,f'ref_{k}.png')
        rows='\n'.join(f'Row {i//6+1}, column {i%6+1}: {X.get(n) or D[n].split(";")[0]}' for i,n in enumerate(ns))
        return ['style.png',f'ref_{k}.png'],f'''A sheet of 36 game icons, square, exactly 6 columns and 6 rows of equal cells.
ref_{k}.png has the old flat icons in the same cells: keep the subject, the direction and the place of each one, and redraw it with colour, material and light.
{rows}
{STYLE}'''
    if k in ANIM:
        ns=[r[0] for r in ANIM[k] for _ in range(6)];ref(ns,f'ref_{k}.png')
        rows='\n'.join(f'Row {i+1}: {w}. Its 6 frames from left to right: {f}' for i,(n,w,f) in enumerate(ANIM[k]))
        return ['style.png',f'ref_{k}.png'],f'''A sprite sheet of animations, square, exactly 6 columns and 6 rows of equal cells. Each row is one object in 6 frames.
ref_{k}.png shows the old flat icons only for the subject and the direction.
{rows}
In a row the object keeps the same place, size, colours and outline; only the named part moves.
{STYLE}'''
    e=json.load(open(f'extra_{k}.json'));return e['refs'],e['text']+'\n'+STYLE.replace('each cell is a sprite of only 32 x 32 big square pixels',e['grid'])
def run(k):
    refs,text=prompt(k);t=time.time()
    ask=f'''Make exactly ONE image with the built-in image_gen tool (one call, no variants, no retries). The attached files are references: the first one is the style. Do not read files, do not run commands and do not check the result. After the call answer only "done".

{text}'''
    a=['/usr/lib/chatgpt/resources/codex','exec','--skip-git-repo-check','-s','read-only','-m','gpt-6.2-sol','--effort','low','--json','-C',H]
    for r in refs:a+=['-i',r]
    p=subprocess.run(a+['-'],input=ask,capture_output=True,text=True,timeout=900)
    open(f'log_{k}.txt','w').write(p.stdout+p.stderr)
    m=re.search(r'"thread_id":"([^"]+)"',p.stdout);tid=m and m[1]
    fs=sorted(glob.glob(os.path.expanduser(f'~/.codex/generated_images/{tid}/*')),key=os.path.getmtime)
    lim=''
    for s in glob.glob(os.path.expanduser(f'~/.codex/sessions/*/*/*/*{tid}*.jsonl')):
        q=re.findall(r'"used_percent":([\d.]+)',open(s).read());lim=q[-2:]
    if fs: Image.open(fs[-1]).save(f'gen_{k}.png')
    print(k,len(fs),fs and Image.open(fs[-1]).size,fs and Image.open(fs[-1]).mode,f'{time.time()-t:.0f}s limits',lim,flush=True)
if __name__=='__main__':
    Image.open('style.webp').convert('RGB').save('style.png')
    with ThreadPoolExecutor(2) as ex:list(ex.map(run,sys.argv[1:]))
