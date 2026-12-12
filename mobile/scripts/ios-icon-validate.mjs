import fs from 'node:fs/promises';import {createRequire} from 'node:module';import crypto from 'node:crypto';import path from 'node:path';import {execFileSync} from 'node:child_process';
const mobile=process.cwd(),out=path.join(mobile,'artifacts/icon-build2'),temp=process.env.RUNNER_TEMP;if(!temp)throw Error('Hosted runner required');await fs.mkdir(out,{recursive:true});const run=(cmd,args,timeout=480000)=>execFileSync(cmd,args,{encoding:'utf8',timeout,maxBuffer:8e6});
const request=JSON.parse(await fs.readFile('ci/testflight-request.json','utf8'));const release=JSON.parse(await fs.readFile('ios-release.json','utf8'));if(!Number.isSafeInteger(request.buildNumber)||request.buildNumber<1||String(request.buildNumber)!==release.buildNumber||request.version!==release.version||request.bundleId!=='com.bosscodemedia.go')throw Error('Unexpected iOS build request');
const sharp=createRequire(import.meta.url)('sharp'),icon='ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png',bytes=await fs.readFile(icon),hash=crypto.createHash('sha256').update(bytes).digest('hex');if(hash!==process.env.GO_APPROVED_ICON_SHA256)throw Error('Icon differs from approved commit');const meta=await sharp(bytes).metadata();if(meta.width!==1024||meta.height!==1024||meta.hasAlpha)throw Error('Invalid Apple icon');
run('npm',['run','build']);run('npx',['cap','sync','ios']);const derived=path.join(temp,'go-icon-build2');
run('xcodebuild',['-project','ios/App/App.xcodeproj','-scheme','App','-configuration','Debug','-sdk','iphonesimulator','-destination','generic/platform=iOS Simulator','-derivedDataPath',derived,'CODE_SIGNING_ALLOWED=NO',`CURRENT_PROJECT_VERSION=${request.buildNumber}`,`MARKETING_VERSION=${request.version}`,'build'],900000);
const app=path.join(derived,'Build/Products/Debug-iphonesimulator/App.app');const plist=JSON.parse(run('plutil',['-convert','json','-o','-',path.join(app,'Info.plist')]));if(plist.CFBundleIdentifier!==request.bundleId||plist.CFBundleVersion!==String(request.buildNumber)||plist.CFBundleShortVersionString!==request.version||!plist.CFBundleIcons?.CFBundlePrimaryIcon?.CFBundleIconFiles?.length)throw Error('Compiled app identifier/version/icons invalid');
const icons=(await fs.readdir(app)).filter(f=>/^AppIcon.*\.png$/.test(f));if(!icons.length)throw Error('No compiled icon PNG found');for(const name of icons)run('sips',['-s','format','png',path.join(app,name),'--out',path.join(out,name)]);
const available=JSON.parse(run('xcrun',['simctl','list','devices','available','-j'])).devices;let device;for(const [runtime,items] of Object.entries(available).reverse()){const d=items.find(d=>d.name==='iPhone 17 Pro');if(d){device={...d,runtime};break;}}if(!device)throw Error('iPhone simulator unavailable');const id=device.udid;let launched=false;try{if(device.state!=='Booted')run('xcrun',['simctl','boot',id]);run('xcrun',['simctl','bootstatus',id,'-b']);run('xcrun',['simctl','status_bar',id,'override','--time','9:41','--batteryState','charged','--batteryLevel','100']);run('xcrun',['simctl','install',id,app]);run('xcrun',['simctl','launch',id,request.bundleId]);launched=true;await new Promise(r=>setTimeout(r,7000));run('xcrun',['simctl','io',id,'screenshot','--type=png',path.join(out,'iphone-build2-startup.png')]);run('xcrun',['simctl','terminate',id,request.bundleId]);await new Promise(r=>setTimeout(r,2000));run('xcrun',['simctl','io',id,'screenshot','--type=png',path.join(out,'iphone-build2-home-icon.png')]);}finally{try{run('xcrun',['simctl','shutdown',id]);}catch{}}
const notice=await fs.readFile(path.join(app,'public/vendor/MAPLIBRE-LICENSE.txt'),'utf8');if(notice!==await fs.readFile('vendor/MAPLIBRE-LICENSE.txt','utf8'))throw Error('Packaged MapLibre license differs');const hook=await fs.readFile(path.join(app,'public/app.js'),'utf8');if(!hook.includes('OPEN-SOURCE SOFTWARE: MAPLIBRE'))throw Error('In-app notice entry missing');
const manifest=JSON.parse(await fs.readFile('build-manifest.json','utf8'));
if(manifest.isolatedTestFixtures)throw Error('QA candidate must use the distribution bundle');
const native=await fs.readFile(path.join(app,'public/native.js'),'utf8');
const html=await fs.readFile(path.join(app,'public/index.html'),'utf8');
const shop='https://www.bosscodemedia.com/shop';
const magazine='magazine.bosscodemedia.com';
for(const url of [shop,magazine]){
  if(!html.includes(url)||!native.includes(url))throw Error('Missing packaged internal route: '+url);
}
for(const symbol of ['function ensureClothingStore','function openClothingProduct','function openClothingCart','function startClothingStripeCheckout','function openMagazineHub','function openMagazineIssue','clothing-cart-panel.show','clothing-back-to-shop']){
  if(!hook.includes(symbol))throw Error('Missing packaged feature: '+symbol);
}
for(const image of ['code-clothing-logo.png','magazine-logo.png']){
  if(!(await fs.stat(path.join(app,'public/images',image))).size)throw Error('Missing packaged image: '+image);
}
run(process.execPath,['--check',path.join(app,'public/app.js')]);
run(process.execPath,['--check',path.join(app,'public/native.js')]);
const bundleFiles=await fs.readdir(app,{recursive:true});
if(bundleFiles.some(file=>/media-fixture\.mp4|isolated-test-fixtures\.js/.test(file)))throw Error('Fixture shipped with native application');
const privacyManifests=bundleFiles.filter(file=>file.endsWith('PrivacyInfo.xcprivacy')).map(file=>({path:file,keys:Object.keys(JSON.parse(run('plutil',['-convert','json','-o','-',path.join(app,file)])))}));
const report={privacyManifests,checkedAt:new Date().toISOString(),sourceCommit:process.env.GITHUB_SHA,approvedIconCommit:'5fd0aa82504e3766c4012d090064431767120e1c',approvedIconSha256:hash,version:request.version,buildNumber:request.buildNumber,internalRoutesPackaged:true,bundleId:request.bundleId,iconSize:[meta.width,meta.height],iconOpaque:!meta.hasAlpha,compiledIconFiles:icons,simulator:device.name,runtime:device.runtime,appLaunched:launched,physicalIPhoneTested:false,fixtures:false};await fs.writeFile(path.join(out,'validation.json'),JSON.stringify(report,null,2));console.log(JSON.stringify(report));
