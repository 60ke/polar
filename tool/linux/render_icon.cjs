// Regenerate from the repository root with @resvg/resvg-js 2.6.2 and ImageMagick.
const fs = require('node:fs');
const { Resvg } = require('@resvg/resvg-js');
const svg = fs.readFileSync('assets/polar.svg', 'utf8');
function write(path, size, source) {
  const image = new Resvg(source, {fitTo: {mode: 'width', value: size}}).render();
  if (image.width !== size || image.height !== size || image.pixels[3] !== 0)
    throw Error('Expected a square icon with transparent corners');
  fs.writeFileSync(path, image.asPng());
}
write('assets/bear.png', 256, svg);
// Keep the artwork inside the macOS icon safe area, without an outer plate.
const mac = svg.replace('viewBox="0 0 380 380"', 'viewBox="-46 -46 472 472"');
for (const size of [16,32,64,128,256,512,1024]) {
  write('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_'+size+'.png',size,mac);
}

for (const [density, size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})) {
  write('android/app/src/main/res/mipmap-'+density+'/ic_launcher.png', size, svg);
}

// iOS clips the icon itself. Supply full-bleed RGB with no alpha channel.
const iosDir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/';
const ios = svg.replace(/<path fill="#78CCFF"[^>]*\/>/, '<rect width="380" height="380" fill="#78CCFF"/>');
const {execFileSync} = require('node:child_process');
for (const item of JSON.parse(fs.readFileSync(iosDir+'Contents.json')).images) {
  const size = parseFloat(item.size)*parseInt(item.scale,10);
  const image = new Resvg(ios,{fitTo:{mode:'width',value:size}}).render();
  execFileSync('convert',['png:-','-strip','PNG24:'+iosDir+item.filename],{input:image.asPng()});
}

// ICO directory followed by independently rendered PNG frames.
const sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256];
const header = Buffer.alloc(6+16*sizes.length);
header.writeUInt16LE(1,2);
header.writeUInt16LE(sizes.length,4);
let offset=header.length;
const frames=sizes.map((size,i)=>{
  const png=new Resvg(svg,{fitTo:{mode:'width',value:size}}).render().asPng();
  const entry=6+i*16;
  header[entry]=header[entry+1]=size%256;
  header.writeUInt16LE(1,entry+4);
  header.writeUInt16LE(32,entry+6);
  header.writeUInt32LE(png.length,entry+8);
  header.writeUInt32LE(offset,entry+12);
  offset+=png.length;
  return png;
});
fs.writeFileSync('windows/runner/resources/app_icon.ico',Buffer.concat([header,...frames]));
