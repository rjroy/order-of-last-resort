from pathlib import Path
import subprocess,sys,json
p=Path(sys.argv[1]);out=Path(sys.argv[2]);assert not out.exists();font=subprocess.check_output(['fc-match','-f','%{file}','sans'],text=True);cmd=['magick','-size','1280x452','xc:#e9ddc7','-font',font,'-fill','#382d29','-pointsize','23','-annotate','+16+32','Body, wings and feet at the same visual scale'];data=json.loads((p/'points.json').read_text());
for i,(n,parts) in enumerate(data):
 x=320*i;cmd += [str(p/(n+'.png')),'-geometry',f'+{x}+45','-composite','-fill','#ad623d','-stroke','none','-draw',f'circle {x+160},236 {x+162},236','-fill','#382d29','-pointsize','16','-annotate',f'+{x+17}+294',['Hold · F1','Walk · F25','Bank · F14','Weight on feet · F57'][i]]
 for part in parts:
  ps=set((round(x+160+a),round(360+b)) for a,b in part);cmd+=['-fill','#735c40','-draw',' '.join(f'circle {a},{b} {a+1},{b}' for a,b in ps)] if ps else []
 cmd+=['-fill','#ad623d','-draw',f'circle {x+160},360 {x+162},360'];
cmd+=['-fill','#382d29','-pointsize','14','-annotate','+17+430','Top: registered cast-camera geometry. Lower: limb vertices within 4.7 cm of ground, seen from above. Rust dot: unchanged origin. Neither view defines occupied tiles.',str(out)];subprocess.run(cmd,check=True)
