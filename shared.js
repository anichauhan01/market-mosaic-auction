const SB=supabase.createClient(CFG.url,CFG.key);
const $=s=>document.querySelector(s);
const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const LBL={product:'Item',brand:'Company',audience:'Audience',crisis:'Crisis',ambassador:'Ambassador'};
function toast(m){const t=$('#toast');t.textContent=m;t.style.display='block';clearTimeout(t.h);t.h=setTimeout(()=>t.style.display='none',3500)}
async function rpc(fn,args){const{data,error}=await SB.rpc(fn,args);if(error){toast(error.message);throw error}return data}
function page(color,role,help){document.body.insertAdjacentHTML('afterbegin',`<div class="bar" style="background:${color}"><b>${role}</b><span>Market Mosaic 2026, Round 2</span><button aria-label="What is this screen?" onclick="document.querySelector('.help').classList.toggle('on')">?</button></div><div class="help">${help}</div><div id="toast"></div>`)}
async function load(){const[s,t,l,g]=await Promise.all([SB.from('state').select().eq('id',1).single(),SB.from('teams').select().order('id'),SB.from('lots').select().order('seq'),SB.from('ledger').select().order('id',{ascending:false}).limit(500)]);
 if(s.error)throw s.error;return{s:s.data,t:t.data,l:l.data,g:g.data}}
function watch(fn){let busy=0,again=0;const go=async()=>{if(busy){again=1;return}busy=1;try{fn(await load())}catch(e){console.error(e)}busy=0;if(again){again=0;go()}};
 go();SB.channel('mm').on('postgres_changes',{event:'*',schema:'public'},go).subscribe();setInterval(go,3000)}
function gate(role,go){const ask=async p=>{const{data}=await SB.rpc('check_staff',{r:role,p});
 if(data){sessionStorage['pw_'+role]=p;$('#gate')?.remove();go(p)}else toast('Wrong password')};
 document.body.insertAdjacentHTML('beforeend','<main id="gate"><div class="card"><h2>Staff password</h2><p><input id="pw" type="password" aria-label="Password"> <button class="btn" id="pwb">Unlock</button></p></div></main>');
 $('#pwb').onclick=()=>ask($('#pw').value);$('#pw').onkeydown=e=>{if(e.key=='Enter')ask(e.target.value)};
 if(sessionStorage['pw_'+role])ask(sessionStorage['pw_'+role])}
let _t=0;setInterval(()=>document.querySelectorAll('[data-end]').forEach(e=>{const r=Math.max(0,Math.ceil((new Date(e.dataset.end)-Date.now())/1000));e.textContent=r+'s';if(r==0&&Date.now()-_t>1500){_t=Date.now();SB.rpc('auto_settle')}}),250);

const R3K=[['si','Strategic Integration',20],['cr','Crisis Response and Relevance',20],['cb','Creative Big Idea and Differentiation',15],['ae','Audience and Channel Execution',10],['vd','Video and Storytelling',10],['pp','Presentation and Persuasion',5]];
const rd=v=>Math.round(v*100)/100;
const crit2=[['judges marks',r=>r.jud],['remaining Mosaic Points',r=>r.pts]];
const crit3=[['Strategic Integration',r=>r.si],['Crisis Response and Relevance',r=>r.cr],['Creative Big Idea and Differentiation',r=>r.cb]];
function r2rows(t){const A=t.filter(x=>x.active!==false),w2=x=>x.r2_wallet??x.wallet,mx=Math.max(...A.map(w2),1);
 return A.map(x=>{const j=Number(x.judge)||0,w=40*w2(x)/mx;return{x,n:x.name,jud:j,pts:w2(x),w,tot:rd(j+w),has:x.judge!=null}})}
function r3rows(t){const F=t.filter(x=>x.finalist&&x.active!==false),mf=Math.max(...F.map(x=>x.wallet),1);
 return F.map(x=>{const o=x.r3||{},j=R3K.reduce((a,[k])=>a+(Number(o[k])||0),0),w=20*x.wallet/mf;
  return{x,n:x.name,si:Number(o.si)||0,cr:Number(o.cr)||0,cb:Number(o.cb)||0,jud:j,w,tot:rd(j+w),has:!!x.r3}})}
function rank(rows,crit,cut){rows.sort((a,b)=>b.tot-a.tot||crit.reduce((d,[,f])=>d||f(b)-f(a),0));
 const notes=[];for(let i=0;i<rows.length-1;i++){const a=rows[i],b=rows[i+1];if(a.tot!==b.tot)continue;
  const c=crit.find(([,f])=>f(a)!==f(b));
  notes.push((cut&&i+1==cut?'Tie at the cut-off. ':'')+a.n+' and '+b.n+' are tied on '+a.tot.toFixed(2)+'. '+(c?a.n+' ranks higher on '+c[0]+' ('+c[1](a)+' against '+c[1](b)+').':'They are level on every tie-break, so the judges need to reach a consensus.'))}
 return notes}
