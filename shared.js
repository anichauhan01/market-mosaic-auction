const SB=supabase.createClient(CFG.url,CFG.key);
const $=s=>document.querySelector(s);
const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const LBL={product:'Item',brand:'Company',audience:'Audience'};
function toast(m){const t=$('#toast');t.textContent=m;t.style.display='block';clearTimeout(t.h);t.h=setTimeout(()=>t.style.display='none',3500)}
async function rpc(fn,args){const{data,error}=await SB.rpc(fn,args);if(error){toast(error.message);throw error}return data}
function page(color,role,help){document.body.insertAdjacentHTML('afterbegin',`<div class="bar" style="background:${color}"><b>${role}</b><span>Market Mosaic 2026, Round 2</span><button aria-label="What is this screen?" onclick="document.querySelector('.help').classList.toggle('on')">?</button></div><div class="help">${help}</div><div id="toast"></div>`)}
async function load(){const[s,t,l,g]=await Promise.all([SB.from('state').select().eq('id',1).single(),SB.from('teams').select().order('id'),SB.from('lots').select().order('seq'),SB.from('ledger').select().order('id',{ascending:false}).limit(500)]);
 if(s.error)throw s.error;return{s:s.data,t:t.data,l:l.data,g:g.data}}
function watch(fn){let busy=0;const go=async()=>{if(busy)return;busy=1;try{fn(await load())}catch(e){console.error(e)}busy=0};
 go();SB.channel('mm').on('postgres_changes',{event:'*',schema:'public'},go).subscribe();setInterval(go,3000)}
function gate(role,go){const ask=async p=>{const{data}=await SB.rpc('check_staff',{r:role,p});
 if(data){sessionStorage['pw_'+role]=p;$('#gate')?.remove();go(p)}else toast('Wrong password')};
 document.body.insertAdjacentHTML('beforeend','<main id="gate"><div class="card"><h2>Staff password</h2><p><input id="pw" type="password" aria-label="Password"> <button class="btn" id="pwb">Unlock</button></p></div></main>');
 $('#pwb').onclick=()=>ask($('#pw').value);$('#pw').onkeydown=e=>{if(e.key=='Enter')ask(e.target.value)};
 if(sessionStorage['pw_'+role])ask(sessionStorage['pw_'+role])}
setInterval(()=>document.querySelectorAll('[data-end]').forEach(e=>{e.textContent=Math.max(0,Math.ceil((new Date(e.dataset.end)-Date.now())/1000))+'s'}),250);
