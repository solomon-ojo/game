// Shared by the player, host and edit pages
const $=i=>document.getElementById(i),esc=s=>String(s??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const store={get:k=>{try{return localStorage.getItem(k)}catch{return null}},set:(k,v)=>{try{v==null?localStorage.removeItem(k):localStorage.setItem(k,v)}catch{}}};
const still=matchMedia('(prefers-reduced-motion:reduce)').matches;
const sb=CFG.url?supabase.createClient(CFG.url,CFG.key,{auth:{persistSession:false}}):null;
if(!sb)document.body.innerHTML='<main><div class="mid"><h1>Almost ready</h1><p>This site is not connected to its database yet.</p></div></main>';
async function rpc(f,a={}){const{data,error}=await sb.rpc(f,a);if(error)throw Error(error.code=='P0001'?error.message:'Connection problem. Trying again…');return data}

// until setup.sql has been run again, use the previous version of the pages
const toOld=()=>location.replace('/old'+(location.pathname=='/'?'':location.pathname));

/* live state: realtime push, with polling as a safety net */
let G=null,V=0,off=0;const now=()=>Date.now()+off;
function live(onState){if(!sb)return;let good=false; // true only while pushes really arrive before our own checks
const take=(v,d)=>{if(d.ver!==3)return toOld();if(v>V){V=v;G=d;onState(G)}};
const pull=async()=>{const t=Date.now();try{const r=await rpc('game_state'),n=Date.now();if(n-t<1500||!V)off=r.now-(t+n)/2;if(r.v>V&&V)good=false;take(r.v,r.data)}catch{}};
const loop=async()=>{await pull();setTimeout(loop,good?3000:800)};loop();
sb.channel('live').on('postgres_changes',{event:'UPDATE',schema:'public',table:'live_state'},p=>{if(p.new?.data){if(p.new.v>V)good=true;take(p.new.v,p.new.data)}else pull()}).subscribe(s=>{if(s=='SUBSCRIBED')pull();else good=false});
addEventListener('visibilitychange',()=>document.hidden||pull());window.pull=pull}

/* after an update to the site, open pages load the new version by themselves between questions */
let build=null;async function fresh(){try{const t=(await(await fetch('/build.txt',{cache:'no-store'})).text()).trim();if(build==null)build=t;else if(t!=build)location.reload()}catch{}}fresh();
setInterval(()=>{if(['lobby','done'].includes(G?.phase)&&!document.querySelector('input:focus'))fresh()},20000);

/* clock: fills #secs and #bar while a question is open */
setInterval(()=>{if(G?.phase!='open')return;const w=G.starts-now();if(w>0){const c=$('cd'),t=String(Math.ceil(w/1000));if(c&&c.textContent!=t){c.textContent=t;window.onCount?.()}return}if(!$('secs'))return;const l=Math.max(0,G.ends-now());$('secs').textContent=Math.ceil(Math.min(l,G.secs*1000)/1000);$('bar').style.width=Math.min(100,l/G.secs/10)+'%';window.onTick?.(l)},100);

// nothing of the question shows before the clock starts
const hidden_=g=>`<p class="big">Ready?</p><p>${g.kind=='emoji'?'The emojis appear':'The question appears'} when the clock starts. You have ${g.secs} seconds. ${g.typed?'Type your answer. ':''}${g.paced?'Think first!':'Be quick!'}</p>`;
const waiting=(g,again)=>{const w=g.phase=='open'?g.starts-now():0,v=V;if(w<=0)return false;setTimeout(()=>V==v&&again(),w+5);return true};
const count_='<div class="mid"><div class="cd" id="cd"></div></div>';
const prompt_=g=>g.kind=='emoji'?`<div class="emo">${esc(g.prompt)}</div>`:`<p class="big${g.prompt.length>70?' long':''}">${esc(g.prompt)}</p>${g.image?`<img class="pic" src="${esc(g.image)}" alt="">`:''}`;
// share of the people who answered, in whole percentages that add up to 100
const percents=c=>{const t=c.reduce((a,b)=>a+b,0);if(!t)return c.map(()=>0);const e=c.map(x=>x*100/t),r=e.map(Math.floor);let left=100-r.reduce((a,b)=>a+b,0);e.map((x,i)=>[x-r[i],i]).sort((a,b)=>b[0]-a[0]||a[1]-b[1]).slice(0,left).forEach(x=>r[x[1]]++);return r};
const results_=(g,mine)=>{const p=percents(g.counts);return`<div class="${optsClass(g)} res">${g.choices.map((c,i)=>`<div class="${i==g.correct?'yes':'no'}"><i style="width:${p[i]}%"></i><b>${'ABCDE'[i]}</b><span>${esc(c)}${i==mine?' <small>(your answer)</small>':''}</span><em>${p[i]}%</em></div>`).join('')}</div>${g.counts.some(x=>x)?'':'<p>Nobody answered this one.</p>'}`};
// typed games: the right answer and the share of people who got it
const typedResult_=g=>{const p=g.sent?Math.round(g.right*100/g.sent):0;return`<p class="big right">${esc(g.answer)}</p><div class="opts res one"><div class="yes"><i style="width:${p}%"></i><span>${g.sent?'got it right':'Nobody answered this one'}</span><em>${p}%</em></div></div>`};
const cardClass=g=>'card'+(g.image?' withpic':'');
const optsClass=g=>'opts'+(g.choices.some(c=>c.length>45)?' longs':'');

/* wheel: every screen plays the same spin from the server's time */
const C=[['#6d0a1f','#fff8f3'],['#fff8f3','#35060f'],['#12523f','#fff8f3'],['#ffc2c8','#35060f']],STAR='M0-34 9-11 33-10 14 5 21 28 0 15-21 28-14 5-33-10-9-11Z',SPIN=6500;
const at=(a,r)=>{a=(a-90)*Math.PI/180;return(r*Math.cos(a)).toFixed(2)+' '+(r*Math.sin(a)).toFixed(2)};
const cut=s=>s.length>20?s.slice(0,19)+'…':s;
const split=s=>{const w=s.split(' ');if(s.length<15||w.length<2)return[cut(s)];let b=null;for(let i=1;i<w.length;i++){const t=[w.slice(0,i).join(' '),w.slice(i).join(' ')],m=Math.max(t[0].length,t[1].length);if(!b||m<b[0])b=[m,t]}return b[1].map(cut)};
function slices(L){const n=L.length,w=360/n;if(n==1)return`<circle r="190" fill="${C[0][0]}"/><text text-anchor="middle" y="-90" fill="#fff8f3">${esc(L[0])}</text>`;
return L.map((p,i)=>{const c=C[i==n-1&&n%4==1?2:i%4],t=split(p);return`<path d="M0 0L${at(i*w,190)}A190 190 0 0 1 ${at((i+1)*w,190)}Z" fill="${c[0]}"/><g transform="rotate(${(i+.5)*w-90})">${t.map((s,j)=>`<text x="178" y="${5+(j-(t.length-1)/2)*16}" text-anchor="end" fill="${c[1]}">${esc(s)}</text>`).join('')}</g>`}).join('')}
function drawWheel(svg,L){svg.innerHTML=`<circle r="209" fill="#ffcf5a"/><circle r="198" fill="#e79a2c"/><g class="disc">${slices(L)}</g>${Array.from({length:24},(_,i)=>`<circle r="4" fill="#fff" transform="rotate(${i*15}) translate(0 -203)"/>`).join('')}<circle r="34" fill="#ffcf5a"/><path d="${STAR}" transform="scale(.8)" fill="#fff8f3"/><g transform="translate(0 -218)"><path d="M-13 10H13L0 46Z" fill="#35060f"/><path d="${STAR}" fill="#ffcf5a" stroke="#35060f" stroke-width="4" stroke-linejoin="round"/></g>`}
const nth=n=>{n=+n;const t=n%100;return n+(t>10&&t<14?'th':{1:'st',2:'nd',3:'rd'}[n%10]||'th')};
function playSpin(svg,s,done,tick){drawWheel(svg,s.list);const w=360/s.list.length,end=360*8-(s.k+.15+s.off*.7)*w,d=svg.querySelector('.disc');let seg=-1;
const f=()=>{if(!d.isConnected)return;const x=still?1:Math.min(1,Math.max(0,(now()-s.at)/SPIN)),r=end*(1-Math.pow(1-x,3.4));d.setAttribute('transform',`rotate(${r})`);const q=Math.floor(r/w);if(q!=seg){seg=q;tick?.()}x<1?requestAnimationFrame(f):done()};f()}
function party(){if(still)return;let c=$('conf');if(!c){c=document.createElement('div');c.id='conf';c.className='conf';document.body.append(c)}c.innerHTML=Array.from({length:60},()=>`<i style="left:${Math.random()*100}%;background:${['#ffcf5a','#ffc2c8','#fff8f3','#2a8a69'][Math.random()*4|0]};animation-delay:${Math.random()*.9}s"></i>`).join('');setTimeout(()=>c.innerHTML='',4200)}
