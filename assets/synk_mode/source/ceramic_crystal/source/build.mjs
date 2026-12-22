import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const P=path.join(root,'sprites'), S=path.join(root,'source');
const palettes={
 tap:['#123d65','#2f77ad','#67a7dc','#97cefa','#cceaff','#f6fdff'],
 hold:['#53300d','#a16a2e','#d4a359','#edc47e','#ffe8b9','#fffaf0'],
 flick:['#702c20','#b94f3a','#ec785b','#ff9d83','#ffd1bd','#fff5eb'],
 guide:['#151b20','#27353d','#46565f','#566c78','#81939c','#adbcc4']
};
const paths={
 tap:'M 102,65 H 534 C 598,65 632,100 632,155 C 632,212 594,245 534,245 H 102 C 42,245 4,212 4,155 C 4,101 39,65 102,65 Z',
 hold:'M 116,65 H 153 Q 162,65 167,77 L 176,96 Q 179,101 190,101 H 446 Q 457,101 460,96 L 469,77 Q 474,65 483,65 H 520 Q 553,65 565,90 L 577,111 Q 581,119 597,122 Q 632,127 632,156 V 181 Q 632,215 601,229 Q 574,245 550,245 H 86 Q 60,245 35,229 Q 4,215 4,181 V 156 Q 4,127 39,122 Q 55,119 59,111 L 71,90 Q 83,65 116,65 Z',
 tail:'M 115,65 H 521 Q 554,65 569,91 L 580,111 Q 586,119 601,124 Q 632,136 632,158 V 180 Q 632,216 601,231 Q 574,245 550,245 H 483 Q 475,245 469,235 L 461,222 Q 456,216 446,216 H 190 Q 180,216 175,222 L 167,235 Q 161,245 153,245 H 86 Q 62,245 35,231 Q 4,216 4,180 V 158 Q 4,136 35,124 Q 50,119 56,111 L 67,91 Q 82,65 115,65 Z',
 collar:'M 120,65 H 516 Q 556,65 578,89 L 616,128 Q 632,144 632,170 Q 632,203 602,225 Q 574,245 522,245 H 114 Q 62,245 34,225 Q 4,203 4,170 Q 4,144 20,128 L 58,89 Q 80,65 120,65 Z',
 flick:'M 107,65 H 529 Q 563,65 586,88 L 610,113 Q 632,136 632,166 Q 632,207 596,228 Q 565,245 544,245 H 92 Q 71,245 40,228 Q 4,207 4,166 Q 4,136 26,113 L 50,88 Q 73,65 107,65 Z'
};
const levels=[.42,1,.82,.61,.40,.23];
const op=(n)=>n.toFixed(3);
const layer=(name,body)=>'<g inkscape:groupmode="layer" inkscape:label="'+name+'" id="'+name.replace(/[^a-zA-Z0-9]/g,'_')+'">'+body+'</g>';
const svg=(w,h,defs,body)=>'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" width="'+w+'" height="'+h+'" viewBox="0 0 '+w+' '+h+'"><defs>'+defs+'</defs>'+body+'</svg>';
const stops=(arr)=>arr.map(([off,c,a])=>'<stop offset="'+off+'" stop-color="'+c+'"'+(a!==undefined?' stop-opacity="'+a+'"':'')+'/>').join('');
const grad=(id,s,x1='0%',y1='0%',x2='0%',y2='100%')=>'<linearGradient id="'+id+'" x1="'+x1+'" y1="'+y1+'" x2="'+x2+'" y2="'+y2+'">'+stops(s)+'</linearGradient>';
const rad=(id,s,cx,cy,r)=>'<radialGradient id="'+id+'" cx="'+cx+'" cy="'+cy+'" r="'+r+'">'+stops(s)+'</radialGradient>';
function asset(type,frame,w,h){
 const pal=palettes[type==='tail'||type==='collar'?'hold':type]; const [dark,shadow,mid,bright,pale,white]=pal;
 const guide=type==='guide'; const p=paths[guide?'tap':type]; const pulse=levels[frame-1];
 const tr=type==='flick'?'translate(66 379)':type==='tail'?'scale(.6226415094 .6206896552)':type==='collar'?'scale(.2075471698 .2068965517)':guide?'scale(.3333333333 .3333333333)':'';
 const d=grad('body',[[0,bright],[.41,mid],[.68,shadow],[.89,shadow],[1,dark]])+
 grad('bodyLight',[[0,white,.56],[.25,pale,.20],[.5,mid,0],[.82,bright,.12],[1,white,.30]],'0%','0%','100%','0%')+
 grad('rim',[[0,white],[.25,pale],[.57,bright],[.86,mid],[1,pale]],'0%','0%','35%','100%')+
 grad('dome',[[0,pale],[.14,bright],[.43,mid],[.78,mid],[.92,bright],[1,pale]],'0%','0%','18%','100%')+
 rad('softbox',[[0,white,.97],[.25,white,.71],[.60,pale,.24],[1,pale,0]],'20%','1%','82%')+
 grad('reflection',[[0,white,.93],[.26,white,.64],[.62,pale,.12],[1,pale,0]],'0%','0%','60%','100%')+
 grad('rimSpec',[[0,white,.08],[.19,white,.98],[.56,white,.80],[1,pale,.14]],'0%','60%','100%','0%')+
 grad('lower',[[0,bright,0],[.53,bright,.06],[1,white,.64]])+
 grad('pulse',[[0,pale,0],[.38,white,.11],[.55,white,.62],[.72,white,.12],[1,pale,0]],'0%','0%','100%','0%')+
 grad('chevTop',[[0,white],[.20,pale],[.5,bright],[1,mid]],'0%','0%','15%','100%')+
 grad('chevSide',[[0,mid],[.6,shadow],[1,dark]])+
 grad('chevFront',[[0,pale],[.32,bright],[.72,mid],[1,shadow]])+
 '<clipPath id="faceClip"><path d="'+p+'"/></clipPath>'+
 '<filter id="soft"><feGaussianBlur stdDeviation="7"/></filter>';
 const shape=(fill,extra='')=>'<path d="'+p+'" fill="'+fill+'" '+extra+'/>';
 const wrap=(name,b)=>layer(name,'<g transform="'+tr+' translate(2 2) scale(.99371069 1)" opacity="'+(guide?.38:1)+'">'+b+'</g>');
 const shell=wrap('01 Sculpted ceramic body','<g transform="translate(0 36)">'+shape('url(#body)','stroke="'+shadow+'" stroke-width="1.5"')+shape('url(#bodyLight)')+'</g>');
 const face=wrap('02 Domed crystal face',shape('url(#dome)','stroke="url(#rim)" stroke-width="5" stroke-linejoin="round"')+
 '<g clip-path="url(#faceClip)">'+shape('url(#softbox)')+
 '<rect x="0" y="115" width="636" height="130" fill="url(#lower)" opacity=".50"/></g>');
 const refl=wrap('03 Soft studio reflections','<g clip-path="url(#faceClip)"><path d="M 15 145 Q 27 79 104 74 Q 205 69 337 77 Q 240 82 154 112 Q 72 131 41 161 Q 20 166 15 145 Z" fill="url(#reflection)" filter="url(#soft)" opacity=".84"/><path d="M 10 178 Q 28 227 102 236 H 534 Q 607 232 626 179" fill="none" stroke="'+white+'" stroke-width="13" opacity=".24" filter="url(#soft)"/></g>');
 let rim=shape('none','stroke="url(#rim)" stroke-width="4" stroke-linejoin="round" opacity=".90"')+
 '<g clip-path="url(#faceClip)"><path d="M 12 152 Q 15 91 102 72 H 534 Q 594 72 620 122" fill="none" stroke="url(#rimSpec)" stroke-width="5.5" stroke-linecap="round" opacity=".95"/><path d="M 16 196 Q 43 242 105 241 H 531 Q 592 239 622 196" fill="none" stroke="'+pale+'" stroke-width="4.5" opacity=".72" stroke-linecap="round"/></g>';
 if(type==='hold') rim+='<path d="M 153 67 Q 162 67 167 79 L 176 98 Q 179 103 190 103 H 446 Q 457 103 460 98 L 469 79 Q 474 67 483 67" fill="none" stroke="'+shadow+'" stroke-width="10" opacity=".63"/><path d="M 155 68 Q 162 68 168 80 L 177 99 Q 179 104 190 104 H 446 Q 457 104 459 99 L 468 80 Q 474 68 481 68" fill="none" stroke="'+pale+'" stroke-width="4" stroke-linecap="round"/>';
 if(type==='tail') rim+='<path d="M 153 242 Q 161 242 167 232 L 175 219 Q 180 214 190 214 H 446 Q 456 214 461 219 L 469 232 Q 475 242 483 242" fill="none" stroke="'+pale+'" stroke-width="4"/>';
 const rimL=wrap('04 Glazed rim and socket',rim);
 const sweepX=[-220,20,100,180,295,430][frame-1];
 const shine=wrap('05 Beat illumination','<g clip-path="url(#faceClip)">'+shape(white,'opacity="'+op(pulse*.13)+'"')+'<rect x="'+sweepX+'" y="54" width="245" height="200" rx="45" fill="url(#pulse)" opacity="'+op(pulse*.38)+'"/><path d="M 12 152 Q 15 91 102 72 H 534" fill="none" stroke="'+white+'" stroke-width="5.5" opacity="'+op(pulse*.38)+'" stroke-linecap="round"/></g>');
 let chevron='';
 if(type==='flick'){
  const cp='M 178 451 Q 172 456 172 466 V 496 Q 172 508 184 503 L 373 389 Q 384 382 395 389 L 584 503 Q 596 508 596 496 V 466 Q 596 456 590 451 L 400 307 Q 384 295 368 307 Z';
  const top='M 178 451 L 368 307 Q 384 295 400 307 L 590 451 Q 596 456 596 466 L 566 459 L 395 334 Q 384 326 373 334 L 202 459 L 172 466 Q 172 456 178 451 Z';
  chevron=layer('06 Directional ceramic chevron','<path d="'+cp+'" transform="translate(0 12)" fill="url(#chevSide)" stroke="'+shadow+'" stroke-width="3"/><path d="'+cp+'" fill="url(#chevFront)" stroke="'+pale+'" stroke-width="3" stroke-linejoin="round"/><path d="'+top+'" fill="url(#chevTop)"/><path d="M 177 452 L 369 308 Q 384 296 399 308 L 590 452" fill="none" stroke="'+white+'" stroke-width="4.5" stroke-linecap="round" opacity=".96"/><path d="M 202 460 L 373 334 Q 384 326 395 334 L 566 460" fill="none" stroke="'+pale+'" stroke-width="4" opacity=".74"/><path d="'+cp+'" fill="'+white+'" opacity="'+op(pulse*.13)+'"/>');
 }
 return {xml:svg(w,h,d,shell+face+refl+rimL+shine+chevron),parts:[shell,face,refl,rimL,shine,chevron],defs:d};
}
const specs=[['tap',636,348],['hold',636,348],['tail',396,216],['flick',768,768],['collar',132,72],['guide',212,116]];
if(process.argv[1]===fileURLToPath(import.meta.url)) for(const [type,w,h] of specs){
 for(const f of (type==='guide'||type==='collar'?[6]:[1,2,3,4,5,6])){
  const name=type+(type==='guide'||type==='collar'?'':f);
  const {xml}=asset(type,f,w,h);
  const file=path.join(S,name+'.svg'); fs.writeFileSync(file,xml);
  const png=path.join(P,name+'.png');
  execFileSync('inkscape',[file,'--export-type=png','--export-filename='+png],{stdio:'ignore'});
  execFileSync('magick',[png,'-profile','/usr/share/color/icc/sRGB.icc','-define','png:color-type=6',png]);
 }
}
export {asset,svg};
