from pathlib import Path
from subprocess import run,check_output
import tempfile,sys
p=Path(sys.argv[1]);out=Path(sys.argv[2]);out.mkdir(exist_ok=False);font=check_output(['fc-match','-f','%{file}','sans'],text=True);bg='#e9ddc7';ink='#382d29';M=lambda args:run(['magick',*map(str,args)],check=True)
selections={'Ready':([1,19,37,55],'Head rises on the inhale; all four feet stay down.'),'Walk':([1,13,25,37],'Four separate plants; the torso shifts across the supporting feet.'),'Hit':([1,7,13,31],'Chin tucks and shoulders yield, then recover.'),'Defeat':([1,13,22,49],'The legs fold as weight rolls onto the side.'),'Roost':([1,22,43,65],'A last small lift, then the chest and jaw settle.'),'Descent':([1,25,46,81],'Bank, brake, take the weight, then fold the mantle.')}
with tempfile.TemporaryDirectory(dir='/tmp/opencode') as dd:
 d=Path(dd);rows=[]
 for n,(sel,desc) in selections.items():
  fr=sorted((p/n).glob('*.png'));assert len(fr)>8;cmd=[]
  for j,file in enumerate(fr):
   if j==len(fr)-1 and n in ('Walk','Ready'):break
   step=(int(fr[j+1].stem)-int(file.stem)) if j<len(fr)-1 else 12;delta=round(100*(int(file.stem)+step-1)/24)-round(100*(int(file.stem)-1)/24);cmd.extend(['(','-delay',str(delta),file,'-background',bg,'-alpha','remove','-alpha','off',')'])
  gif=out/(n+'.gif');M([*cmd,'-loop','0',gif]);dec=check_output(['magick','identify','-format','%n ',str(gif)]).split();assert len(dec)==len(fr)-(n in ('Ready','Walk'))
  strip=d/(n+'.png');cmd=['-size','1000x178','xc:'+bg,'-font',font,'-fill',ink,'-pointsize','18','-annotate','+18+23',n,'-pointsize','14','-annotate','+147+23',desc];
  for i,v in enumerate(sel):
   file=min(fr,key=lambda f:abs(int(f.stem)-v));cmd+=['(',file,'-resize','210x128',')','-geometry','+'+str(18+245*i)+'+29','-composite','-pointsize','12','-annotate','+'+str(24+245*i)+'+163','F'+file.stem.lstrip('0')];
  M([*cmd,'-stroke','#c4b7a0','-draw','line 15,177 985,177',strip]);rows.append(strip)
 M([*rows,'-append',out/'motion-strip.jpg']);(out/'playback.html').write_text('<!doctype html><meta charset=utf-8><title>Retired Dragon motion studies</title><style>body{margin:2em;background:#e9ddc7;color:#382d29;font:16px system-ui}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(310px,1fr));gap:1.5em}figure{margin:0}img{width:100%;max-width:440px}figcaption{max-width:28em}</style><h1>The Retired Dragon</h1><p>24 fps native actions sampled at 8 drawings per second. One-shots replay with a short review hold.</p><main>'+''.join(f'<figure><img src="{n}.gif" alt="{n} animation"><figcaption><b>{n}</b> · {desc}</figcaption></figure>' for n,(_,desc) in selections.items())+'</main>')
