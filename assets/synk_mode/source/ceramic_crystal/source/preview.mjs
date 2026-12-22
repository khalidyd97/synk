import fs from 'node:fs'; import path from 'node:path'; import {fileURLToPath} from 'node:url'; import {execFileSync} from 'node:child_process';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..'), P=path.join(root,'sprites'), V=path.join(root,'preview');
const read=(name,gray)=>{const f=path.join(P,name+'.png');const b=gray?execFileSync('magick',[f,'-colorspace','Gray','-colorspace','sRGB','PNG32:-']):fs.readFileSync(f); return 'data:image/png;base64,'+b.toString('base64')};
const image=(name,x,y,width,gray)=>{
 let ratios={tap6:348/636,hold6:348/636,tail6:216/396,guide:116/212,flick6:1};
 let ww=name==='flick6'?width*768/630:width, h=ww*ratios[name], cy=name==='flick6'?553/768:.5;
 return '<image href="'+read(name,gray)+'" x="'+(x-ww/2)+'" y="'+(y-h*cy)+'" width="'+ww+'" height="'+h+'"/>';
};
function road(x,y,scale,gray){
 const gold=gray?'#b6b6b6':'#ffcc61', bright=gray?'#f5f5f5':'#fff4c4';
 return '<g transform="translate('+x+' '+y+') scale('+scale+')"><rect width="360" height="315" rx="10" fill="#08090b"/>'
 +'<path d="M 103 5 H 257 L 355 300 H 5 Z" fill="url(#road)" stroke="#5e646b" stroke-width="1.1"/>'
 +'<path d="M 154 5 L 120 300 M 206 5 L 240 300" stroke="#34383e" stroke-width=".6" fill="none"/>'
 +'<path d="M 103 5 L 5 300 M 257 5 L 355 300" stroke="#b3bac2" stroke-width="1" opacity=".7" fill="none"/>'
 +'<path d="M 133 96 L 119 126 M 227 96 L 241 126" stroke="#242830" fill="none" opacity=".8"/>'
 +'<path d="M 167 92 L 193 92 L 200 231 L 160 231 Z" fill="'+gold+'" fill-opacity=".29" stroke="'+gold+'" stroke-opacity=".69" stroke-width="1.2"/><path d="M 170 92 L 190 92 L 196 231 L 164 231 Z" fill="'+bright+'" fill-opacity=".26"/>'
 +image('tap6',125,35,34,gray)+image('tap6',236,58,44,gray)+image('tail6',180,89,52,gray)
 +image('tap6',104,110,53,gray)+image('tap6',91,162,66,gray)+image('tap6',67,245,80,gray)
 +image('hold6',180,245,80,gray)+image('flick6',294,245,80,gray)
 +'<rect x="5" y="286" width="350" height="14" rx="4" fill="#111317" stroke="#aaaeb4" stroke-width="1.0"/>'
 +image('guide',67,292,63,gray)+image('guide',180,292,63,gray)+image('guide',294,292,63,gray)
 +'</g>';
}
const svg='<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="822" viewBox="0 0 1200 822"><defs><linearGradient id="road" x1="0%" y1="0%" x2="0%" y2="100%"><stop stop-color="#181b20"/><stop offset="1" stop-color="#101216"/></linearGradient></defs><rect width="1200" height="822" fill="#181a1e"/><g font-family="Arial, sans-serif" fill="#f4f4f5"><text x="35" y="48" font-size="29" font-weight="bold">SYNK / CERAMIC CRYSTAL</text><text x="35" y="74" font-size="14" fill="#b9bcc2">RESTING FRAME 06 • GAMEPLAY-SCALE CHECK</text><text x="35" y="111" font-size="15" font-weight="bold">COLOUR  /  80 PX</text><text x="35" y="461" font-size="15" font-weight="bold">GRAYSCALE  /  80 PX</text><text x="430" y="111" font-size="15" font-weight="bold">2× ZOOM  /  160 PX</text></g>'+road(35,122,1,false)+road(35,472,1,true)+road(430,122,2,false)+'<g fill="#d4d5da" font-family="Arial" font-size="15" text-anchor="middle"><text x="564" y="779">TAP</text><text x="790" y="779">HOLD</text><text x="1018" y="779">FLICK</text></g></svg>';
fs.writeFileSync(path.join(V,'gameplay_preview.svg'),svg);
execFileSync('inkscape',[path.join(V,'gameplay_preview.svg'),'--export-type=png','--export-filename='+path.join(V,'SYNK_Ceramic_Crystal_Preview.png')],{stdio:'ignore'});
