import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const P=path.join(root,'sprites'), S=path.join(root,'source');
const palettes={
 tap:['#071d39','#0a3c72','#126cb2','#41b9ef','#9deaff','#f1fdff'],
 hold:['#3a2206','#784207','#bd821a','#efb840','#ffe299','#fff9dc'],
 flick:['#49160f','#942d18','#d34b26','#ff8054','#ffc3a1','#fff4e9'],
 guide:['#14191d','#232c32','#38474f','#53666c','#72858a','#9aa8a8']
};
const paths={
 tap:'M 103,65 H 533 C 594,65 632,105 632,151 C 632,205 586,245 533,245 H 103 C 50,245 4,205 4,151 C 4,105 42,65 103,65 Z',
 hold:'M 114,65 H 158 L 175,98 H 461 L 478,65 H 522 L 614,120 Q 632,133 632,152 L 632,183 Q 632,197 613,209 L 550,245 H 86 L 23,209 Q 4,197 4,183 V 152 Q 4,133 22,120 Z',
 tail:'M 112,65 H 524 L 608,115 Q 632,130 632,153 V 183 Q 632,198 607,211 L 545,245 H 475 L 458,222 H 178 L 161,245 H 91 L 29,211 Q 4,198 4,183 V 153 Q 4,130 28,115 Z',
 collar:'M 120,65 H 516 L 612,111 Q 632,122 632,146 V 185 Q 632,204 606,216 L 522,245 H 114 L 30,216 Q 4,204 4,185 V 146 Q 4,122 24,111 Z',
 flick:'M 103,65 H 533 L 605,100 Q 632,116 632,150 V 177 Q 632,204 607,218 L 541,245 H 95 L 29,218 Q 4,204 4,177 V 150 Q 4,116 31,100 Z'
};
const levels=[.46,1.0,.84,.60,.38,.24];
const op=(n)=>n.toFixed(3);
const layer=(name,body)=>'<g inkscape:groupmode="layer" inkscape:label="'+name+'" id="'+name.replace(/[^a-zA-Z0-9]/g,'_')+'">'+body+'</g>';
const svg=(w,h,defs,body)=>'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" width="'+w+'" height="'+h+'" viewBox="0 0 '+w+' '+h+'"><defs>'+defs+'</defs>'+body+'</svg>';
const grad=(id,stops,x1='0%',y1='0%',x2='0%',y2='100%')=>'<linearGradient id="'+id+'" x1="'+x1+'" y1="'+y1+'" x2="'+x2+'" y2="'+y2+'">'+stops.map(([off,c,a])=>'<stop offset="'+off+'" stop-color="'+c+'"'+(a!==undefined?' stop-opacity="'+a+'"':'')+'/>').join('')+'</linearGradient>';
function asset(type,frame,w,h){
 const pal=palettes[type==='tail'||type==='collar'?'hold':type]; const [dark,shadow,mid,bright,pale,white]=pal;
 const p=paths[type==='guide'?'tap':type]; const pulse=levels[frame-1]; const guide=type==='guide';
 const tr=type==='flick'?'translate(66 379)':type==='tail'?'scale(.6226415094 .6206896552)':type==='collar'?'scale(.2075471698 .2068965517)':guide?'scale(.3333333333 .3333333333)':'';
 const d=grad('side',[[0,dark],[.31,mid],[.57,pale],[.66,bright],[.83,shadow],[1,dark]])+
 grad('edge',[[0,white],[.18,pale],[.40,bright],[.68,shadow],[.92,white],[1,pale]],'0%','0%','45%','100%')+
 grad('face',[[0,bright],[.23,mid],[.65,shadow],[.87,mid],[1,bright]],'7%','0%','81%','100%')+
 grad('upper',[[0,white,.98],[.29,pale,.75],[1,bright,0]],'0%','0%','92%','100%')+
 grad('spec',[[0,white,0],[.17,white,.98],[.48,pale,.9],[.84,pale,.25],[1,white,0]],'0%','0%','100%','0%')+
 grad('lower',[[0,bright,0],[.56,pale,.13],[1,white,.64]])+
 grad('sweep',[[0,white,0],[.32,white,0],[.53,white,.9],[.70,pale,.20],[1,white,0]],'0%','0%','100%','0%')+
 grad('chev',[[0,white],[.21,pale],[.55,bright],[1,mid]],'8%','0%','84%','100%')+
 '<clipPath id="faceClip"><path d="'+p+'"/></clipPath>';
 const shape=(fill,extra='')=>'<path d="'+p+'" fill="'+fill+'" '+extra+'/>';
 const wrap=(name,b)=>layer(name,'<g transform="'+tr+' translate(2 2) scale(.99371069 1)" opacity="'+(guide?.46:1)+'">'+b+'</g>');
 const shell=wrap('01 Glass extrusion',
 '<g transform="translate(0 36)">'+shape('url(#side)','stroke="'+pale+'" stroke-width="1.5"')+'</g>'+
 '<path d="M 10 185 Q 48 252 103 254 H 533 Q 587 251 626 185 L 625 208 Q 590 278 533 280 H 103 Q 46 278 11 215 Z" fill="url(#side)" opacity="'+(type==='tap'||guide?.8:.35)+'"/>'+
 '<g transform="translate(0 32)">'+shape('none','stroke="'+pale+'" stroke-width="3" opacity=".70"')+'</g>');
 const face=wrap('02 Optical glass face',shape('url(#face)','stroke="url(#edge)" stroke-width="5" stroke-linejoin="round"')+
 '<g clip-path="url(#faceClip)"><path d="M 0 65 H 636 V 245 H 0 Z" fill="url(#lower)" opacity=".72"/>'+
 '<path d="M -10 40 H 390 L 221 149 L -10 202 Z" fill="url(#upper)" opacity=".65"/>'+
 '</g>');
 let facets=type==='tap'||guide?
 [[ '4,130 97,65 207,65 132,151 4,186',white,.25],['97,65 207,65 132,151',white,.52],['207,65 415,65 269,149 132,151',pale,.28],['415,65 633,86 533,159 269,149',mid,.65],['132,151 269,149 393,245 95,245',bright,.33],['269,149 533,159 393,245',pale,.15],['533,159 632,95 632,245 393,245',bright,.26],['4,186 132,151 95,245',dark,.43]]:
 [[ '0,115 114,65 216,65 137,161 3,197',white,.42],['114,65 216,65 137,161',white,.58],['216,65 420,65 403,98 233,98 137,161',pale,.18],['420,65 522,65 632,134 496,165',bright,.39],['137,161 233,98 403,98 496,165',mid,.35],['137,161 496,165 550,245 86,245',pale,.21],['496,165 632,134 612,213 550,245',shadow,.31],['0,197 137,161 86,245',dark,.30]];
 if(type==='tail'||type==='collar'||type==='flick') facets=facets.map(x=>x);
 const facetsLayer=wrap('03 Large cut facets','<g clip-path="url(#faceClip)">'+facets.map(([pts,c,a])=>'<polygon points="'+pts+'" fill="'+c+'" opacity="'+op(a*(.85+pulse*.15))+'"/>').join('')+
 '<path d="M 5 180 L 130 151 L 270 149 L 420 65" stroke="'+white+'" stroke-width="1.6" opacity=".28" fill="none"/>'+
 '<path d="M 270 149 L 394 245 L 533 159" stroke="'+pale+'" stroke-width="1.3" opacity=".23" fill="none"/></g>');
 let bevel=shape('none','stroke="url(#edge)" stroke-width="4.5" stroke-linejoin="round" opacity=".95"')+
 '<g clip-path="url(#faceClip)"><path d="M 5 199 Q 54 237 104 237 H 532 Q 582 236 631 196" stroke="'+pale+'" stroke-width="8" fill="none" opacity=".55"/>'+
 '<path d="M 5 199 Q 54 241 104 241 H 532 Q 582 240 631 196" stroke="'+white+'" stroke-width="2.5" fill="none" opacity=".94"/>'+
 '<path d="M 13 151 Q 12 90 100 72 H 529" stroke="url(#spec)" stroke-width="6" fill="none" stroke-linecap="round" opacity="'+op(.64+pulse*.35)+'"/>'+
 '<path d="M 30 125 Q 45 91 105 78 L 188 78 L 131 122 L 60 137 Z" fill="url(#upper)" opacity="'+op(.40+pulse*.34)+'"/>'+
 '<path d="M 5 175 H 631 V 245 H 5 Z" fill="url(#lower)" opacity="'+op(.12+pulse*.27)+'"/>'+
 '</g>';
 if(type==='hold') bevel+='<path d="M 158 67 L 175 100 H 461 L 478 67" fill="none" stroke="'+dark+'" stroke-width="13" stroke-linejoin="round" opacity=".75"/><path d="M 158 68 L 175 101 H 461 L 478 68" fill="none" stroke="'+pale+'" stroke-width="5" stroke-linejoin="round"/>';
 if(type==='tail') bevel+='<path d="M 161 244 L 178 222 H 458 L 475 244" fill="none" stroke="'+pale+'" stroke-width="4" stroke-linejoin="round"/>';
 const rim=wrap('04 Polished bevel and socket',bevel);
 const sweepX=[-210,35,95,190,285,430][frame-1];
 const shine=wrap('05 Beat lighting','<g clip-path="url(#faceClip)"><path d="M '+sweepX+' 32 H '+(sweepX+230)+' L '+(sweepX+35)+' 275 H '+(sweepX-195)+' Z" fill="url(#sweep)" opacity="'+op(pulse*.42)+'"/>'+shape(pale,'opacity="'+op(pulse*.105)+'"')+'</g>'+shape('none','stroke="'+white+'" stroke-width="2.2" opacity="'+op(.32+pulse*.58)+'"'));
 let chevron='';
 if(type==='flick'){
  const cp='M 171 461 L 384 301 L 597 461 L 597 500 L 384 367 L 171 500 Z';
  const inner='M 171 461 L 384 301 L 597 461 L 560 472 L 384 344 L 208 472 Z';
  chevron=layer('06 Directional prism','<path d="'+cp+'" transform="translate(0 12)" fill="'+dark+'" stroke="'+pale+'" stroke-width="2"/><path d="'+cp+'" fill="url(#chev)" stroke="'+pale+'" stroke-width="4" stroke-linejoin="round"/><path d="'+inner+'" fill="url(#upper)" opacity=".82"/><path d="M 384 301 L 384 344 L 208 472 L 171 461 Z" fill="'+white+'" opacity=".30"/><path d="M 384 344 L 560 472 L 597 461 L 597 500 L 384 367 Z" fill="'+shadow+'" opacity=".73"/><path d="M 171 461 L 384 301 L 597 461" fill="none" stroke="'+white+'" stroke-width="5" stroke-linejoin="round" opacity="'+op(.92)+'"/><path d="M 208 472 L 384 344 L 560 472" fill="none" stroke="'+pale+'" stroke-width="3" opacity=".86"/><path d="'+cp+'" fill="'+pale+'" opacity="'+op(pulse*.09)+'"/>');
 }
 return {xml:svg(w,h,d,shell+face+facetsLayer+rim+shine+chevron),parts:[shell,face,facetsLayer,rim,shine,chevron],defs:d};
}
const specs=[['tap',636,348],['hold',636,348],['tail',396,216],['flick',768,768],['collar',132,72],['guide',212,116]];
if(process.argv[1]===fileURLToPath(import.meta.url)) for(const [type,w,h] of specs){
 for(const f of (type==='guide'||type==='collar'?[6]:[1,2,3,4,5,6])){
  const name=type+(type==='guide'||type==='collar'?'':f);
  const {xml}=asset(type,f,w,h);
  const file=path.join(S,name+'.svg');
  fs.writeFileSync(file,xml.replace('http://www.inkscape.org/namespaces/inkscape','http://www.inkscape.org/namespaces/inkscape'));
  const png=path.join(P,name+'.png');
  execFileSync('inkscape',[file,'--export-type=png','--export-filename='+png],{stdio:'ignore'});
  execFileSync('magick',[png,'-profile','/usr/share/color/icc/sRGB.icc','-define','png:color-type=6',png]);
 }
}
export {asset,svg};
