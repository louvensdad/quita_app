// Os scripts que o Angular carrega (public/js) precisam ser os mesmos verificados pelos testes do app-v3 (dist/js).
const {strict:assert}=require('node:assert');const fs=require('node:fs');const path=require('node:path');
const root=path.join(__dirname,'..');let n=0;
for(const f of ['engine.js','model.js','store.js']){
  assert.equal(fs.readFileSync(path.join(root,'public/js',f),'utf8'),fs.readFileSync(path.join(root,'dist/js',f),'utf8'),f+' divergiu de dist/js');n++;
}
const sw=fs.readFileSync(path.join(root,'public/sw.js'),'utf8');
assert(/startsWith\('\/api\/'\)/.test(sw),'o service worker não pode guardar respostas da API');n++;
const manifest=JSON.parse(fs.readFileSync(path.join(root,'public/manifest.webmanifest'),'utf8'));
for(const icon of manifest.icons)assert(fs.existsSync(path.join(root,'public',icon.src)),icon.src+' ausente');
assert(manifest.icons.some(i=>i.purpose==='maskable')&&manifest.icons.some(i=>i.sizes==='512x512')&&manifest.icons.some(i=>i.sizes==='192x192'));n++;
console.log(n+' verificações de sincronia do front-end.');
