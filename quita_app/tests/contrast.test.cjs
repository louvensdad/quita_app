// Contraste WCAG 2.1 dos pares de texto usados na interface, nos temas claro e escuro do Quita Mobile Design Kit
// (mínimo AA 4,5:1). A camada do kit fica no fim de src/styles.css e vale em todas as fases da jornada.
const {strict:assert}=require('node:assert');const fs=require('node:fs');const path=require('node:path');
const root=path.join(__dirname,'..');
const parse=block=>Object.fromEntries([...block.matchAll(/--([\w-]+):\s*([^;]+);/g)].map(m=>[m[1],m[2].trim()]));
const css=fs.readFileSync(path.join(root,'src/styles.css'),'utf8');
const block=sel=>{const i=css.lastIndexOf(sel+' {');assert(i>=0,'sem bloco '+sel);const body=css.slice(i);return parse(body.slice(0,body.indexOf('}')+1))};
const light=block(':root, :root[data-phase]');
const dark={...light,...block(':root[data-theme="dark"], :root[data-theme="dark"][data-phase]')};
const auto={...light,...block(':root[data-theme="auto"], :root[data-theme="auto"][data-phase]')};
assert.deepEqual(auto,dark,'o tema automático escuro precisa ser igual ao escuro');
// Tokens do kit (04-especificacao/tokens.json) presentes como estão
for(const [k,v] of Object.entries({'k-bg':'#03110D','k-surface':'#081E17','k-raised':'#103226','k-primary':'#00C875','k-accent':'#B7F52C','k-gold':'#FFCA46','k-text':'#F5FAF7'})) assert.equal(light[k],v,k);
assert.equal(dark.bg,'#03110D');assert.equal(dark.surface,'#081E17');assert.equal(light.bg,'#F3F8F4');assert.equal(light.ink,'#10291E');
const resolve=(t,v)=>{let x=v;for(let i=0;i<5&&/var\(/.test(x);i++)x=x.replace(/var\(--([\w-]+)(?:,[^)]*)?\)/,(_,n)=>t[n]);return x};
const lum=hex=>{const h=hex.replace('#','');const c=[0,2,4].map(i=>parseInt(h.slice(i,i+2),16)/255).map(v=>v<=.03928?v/12.92:((v+.055)/1.055)**2.4);return .2126*c[0]+.7152*c[1]+.0722*c[2]};
const ratio=(a,b)=>{const[x,y]=[lum(a),lum(b)].sort((p,q)=>q-p);return(x+.05)/(y+.05)};
const pairs=[
 ['ink','bg'],['ink','surface'],['ink-2','surface'],['ink-3','surface'],['ink-3','bg'],['ink-3','surface-2'],['ink-2','surface-2'],['ink-3','surface-3'],
 ['warn-ink','warn-bg'],['danger-ink','danger-bg'],['info-ink','info-bg'],['ok-ink','ok-bg'],['accent-ink','accent-soft'],['accent-ink','surface'],
 ['primary-ink','primary-bg'],['primary-ink','primary-hover'],['lime-ink','lime'],['danger-ink','surface'],['ok-ink','surface'],['warn-ink','surface'],
 ['k-text','hero-a'],['k-text','hero-b'],['hero-hi','hero-a'],['hero-hi','hero-b'],['hero-hi-2','hero-a'],
 // cartão "Disponível" do Hoje (cores fixas)
 ['#CFE0D6','#0F4A33'],['#ABC0B6','#062118'],['#03110D','k-accent'],['k-text','k-raised']
];
let n=0;const fails=[];
for(const[name,t]of [['claro',light],['escuro',dark]])for(const[f,b]of pairs){
  const fg=f.startsWith('#')?f:resolve(t,t[f]),bg=b.startsWith('#')?b:resolve(t,t[b]);
  const r=ratio(fg,bg);n++;if(r<4.5)fails.push(`${name}: ${f} sobre ${b} = ${r.toFixed(2)}`);
}
assert.deepEqual(fails,[],'Pares abaixo de 4,5:1:\n'+fails.join('\n'));
console.log(n+' pares de contraste AA verificados (claro e escuro, tokens do design kit).');
