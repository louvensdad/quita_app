const {strict:assert}=require('node:assert');const E=require('../dist/js/engine.js');
const debt=(id,balance,rate,minimum=0,essential=false,extra={})=>({id,name:'Dívida '+id,balance,rate,minimum,essential,...extra});
let n=0;const t=(name,fn)=>{fn();n++};
// --- cenários herdados da v2 (comportamento preservado)
t('zero juros e pagamento exato',()=>{const r=E.simulate([debt(1,1000,0)],100);assert.equal(r.months,10);assert.equal(r.interest,0);assert(r.ok);assert.equal(r.schedule.reduce((s,x)=>s+x.paid,0),1000)});
t('juros iguais ao pagamento: sem amortização',()=>{const r=E.simulate([debt(1,1000,10)],100);assert(!r.ok);assert.equal(r.months,600)});
t('pagamento acima do saldo não cria saldo negativo',()=>{const r=E.simulate([debt(1,1000,10)],1100);assert.equal(r.months,1);assert.equal(r.interest,100)});
t('extra imediato',()=>{const r=E.simulate([debt(1,1000,0)],100,'snow',{extra:500});assert.equal(r.months,5);assert.equal(r.points[0],500)});
t('imprevisto limitado a zero no primeiro mês',()=>{const r=E.simulate([debt(1,1000,0)],100,'snow',{shock:300});assert.equal(r.months,11);assert.equal(r.schedule[0].paid,0)});
t('extra quita tudo na hora',()=>{const r=E.simulate([debt(1,1000,10)],100,'snow',{extra:2000});assert.equal(r.months,0);assert.equal(r.interest,0);assert(r.ok)});
t('essencial prevalece na ordem',()=>assert.deepEqual(E.order([debt(1,100,10),debt(2,500,1,0,true)],'avalanche').map(d=>d.id),[2,1]));
const ds=[debt(1,600,1,30),debt(2,2000,15,100)];
t('avalanche custa menos juros e não altera a entrada',()=>{const snap=JSON.stringify(ds);const s=E.simulate(ds,400,'snow'),a=E.simulate(ds,400,'avalanche');assert(a.interest<s.interest);assert.equal(JSON.stringify(ds),snap)});
t('conservação: pago = principal + juros, nunca acima do orçamento, saldo nunca negativo',()=>{for(const m of['snow','avalanche']){const s=E.simulate(ds,400,m),p=ds.reduce((a,d)=>a+d.balance,0);assert(Math.abs(s.totalPaid-p-s.interest)<1e-9);assert(Math.abs(s.schedule.reduce((a,x)=>a+x.paid,0)-s.totalPaid)<1e-9);assert(s.schedule.every(x=>x.paid<=400+1e-9&&x.balance>=0))}});
t('lista vazia',()=>assert(E.simulate([],0).ok));
// --- novos na v3
t('taxa desconhecida (null) é sinalizada e não vira zero silencioso',()=>{const r=E.simulate([debt(1,1000,null,100)],100);assert.deepEqual(r.assumed,[1]);const h=E.simulate([debt(1,1000,null,100)],200,'snow',{unknownRate:5});assert(h.interest>0);assert.equal(E.simulate([debt(1,1000,null,100)],200).interest,0)});
t('hipótese de taxa muda a ordem da avalanche',()=>{const o=E.order([debt(1,500,3),debt(2,500,null)],'avalanche',10).map(d=>d.id);assert.deepEqual(o,[2,1])});
t('ajustes mensais: bico de 3 meses e perda de renda',()=>{const a=E.simulate([debt(1,1200,0)],100,'snow',{adjustments:[{from:1,to:3,amount:100}]});assert.equal(a.months,9);const b=E.simulate([debt(1,1000,0)],100,'snow',{adjustments:[{from:2,to:3,amount:-100}]});assert.equal(b.months,12);assert.equal(b.schedule[1].paid,0)});
t('ajuste negativo maior que o pagamento limita a zero',()=>{const r=E.simulate([debt(1,300,0)],100,'snow',{adjustments:[{from:1,to:1,amount:-500}]});assert.equal(r.schedule[0].paid,0);assert.equal(r.months,4)});
t('primeiro mês: lista o que pagar em cada dívida',()=>{const r=E.simulate([debt(1,1000,0,100),debt(2,200,0,50)],400);const m=Object.fromEntries(r.firstMonth.payments.map(p=>[p.id,p.amount]));assert.equal(m[2],200);assert.equal(m[1],200);assert.equal(r.firstMonth.pool,400)});
t('dívida fixa (acordo) só recebe a parcela',()=>{const r=E.simulate([debt(1,300,0,50,false,{fixed:true}),debt(2,1000,0,50)],300);const m=Object.fromEntries(r.firstMonth.payments.map(p=>[p.id,p.amount]));assert.equal(m[1],50);assert.equal(m[2],250)});
t('composição: juros + principal = pago',()=>{const r=E.simulate(ds,400);for(const x of r.schedule)assert(Math.abs(x.interestPortion+x.principalPortion-x.paid)<1e-9)});
t('diagnóstico: juros maiores que a parcela',()=>{const g=E.diagnose([debt(1,1000,10,50),debt(2,1000,1,50),debt(3,1000,null,50)]);assert.equal(g[0].minimumCoversInterest,false);assert.equal(g[1].minimumCoversInterest,true);assert.equal(g[2].rateKnown,false)});
t('taxa implícita: 12 parcelas de 100 sobre 1000 financiados ≈ 2,92% a.m.',()=>{const r=E.impliedRate(1000,100,12);assert(r>2.9&&r<2.95,String(r));assert.equal(E.impliedRate(1000,100,10),0);assert.equal(E.impliedRate(0,10,3),null);assert(Math.abs(E.impliedRate(1000,1100,1)-10)<1e-3)});
t('mês apertado: essencial primeiro, depois maior taxa, e mostra o que falta',()=>{const a=E.allocateTight([debt(1,500,5,100),debt(2,500,20,100),debt(3,500,1,100,true)],250);assert.deepEqual(a.rows.map(r=>r.id),[3,2,1]);assert.deepEqual(a.rows.map(r=>r.status),['full','full','partial']);assert.equal(a.shortfall,50);assert.equal(a.left,0)});
t('acordo: compara parcelado e à vista com o plano atual',()=>{const d=[debt(1,1000,10,100),debt(2,500,0,50)];const c=E.compareAgreement(d,1,{entry:100,parcel:60,installments:10,cash:600},400,'snow');assert(c.base.ok&&c.installment.ok&&c.cash.ok);assert(c.installment.cost<c.base.cost);assert.equal(c.cash.cost>=600,true);assert(c.installment.months>=10)});
t('acordo sem parcela não inventa resultado',()=>{const c=E.compareAgreement([debt(1,1000,0,100)],1,{entry:0,parcel:0,installments:1},200,'snow');assert.equal(c.installment,undefined)});
console.log(n+' cenários do motor verificados.');
