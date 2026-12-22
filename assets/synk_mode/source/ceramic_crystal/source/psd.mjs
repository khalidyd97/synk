import {asset,svg} from './build.mjs';
import fs from 'node:fs';import os from 'node:os';import path from 'node:path';import {fileURLToPath} from 'node:url';import {execFileSync} from 'node:child_process';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'synk-layers-')); const W=1440,H=1220;
const layout=[['tap',636,348,40,10],['hold',636,348,750,10],['flick',768,768,10,375],['tail',396,216,850,470],['collar',132,72,850,750],['guide',212,116,1080,725]];
const names=['Ceramic body','Domed crystal face','Soft studio reflections','Glazed rim and socket','Beat illumination','Directional ceramic chevron'];
const layers=[];
for(const [type,w,h,x,y] of layout){
 const {parts,defs}=asset(type,6,w,h);
 for(let i=0;i<parts.length;i++){
  if(!parts[i]) continue;
  const file=path.join(tmp,type+'-'+i+'.svg'), raw=path.join(tmp,type+'-'+i+'.png'), out=path.join(tmp,type+'-'+i+'-placed.png');
  fs.writeFileSync(file,svg(w,h,defs,parts[i]));
  execFileSync('inkscape',[file,'--export-type=png','--export-filename='+raw],{stdio:'ignore'});
  execFileSync('magick',['-size',W+'x'+H,'xc:none',raw,'-geometry','+'+x+'+'+y,'-compose','over','-composite','-set','label',type.toUpperCase()+' / '+names[i],out]);
  layers.push([out,type.toUpperCase()+' / '+names[i]]);
 }
}
const merged=path.join(tmp,'merged.png');
execFileSync('magick',[...layers.map(([p])=>p),'-background','none','-layers','merge','+repage',merged]);
const args=[merged];
for(const [p,name] of [...layers].reverse())args.push('(',p,'-set','label',name,')');
args.push('-colorspace','sRGB','-type','TrueColorAlpha','-depth','8',path.join(root,'SYNK_Ceramic_Crystal_Master.psd'));
execFileSync('magick',args,{stdio:'inherit'});
fs.rmSync(tmp,{recursive:true,force:true});
