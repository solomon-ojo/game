// local test copy of Supabase: same SQL, same calls
import {PGlite} from '@electric-sql/pglite';import http from 'http';import fs from 'fs';
const db=new PGlite();await db.exec("create role anon;create role authenticated;create publication supabase_realtime;");
const sql=fs.readFileSync(process.env.SQL||'supabase/setup.sql','utf8');
// FROM=old-setup.sql starts from an earlier version; opening /upgrade then runs the current one
if(process.env.FROM){await db.exec(fs.readFileSync(process.env.FROM,'utf8'))}else await db.exec(sql);const r=await db.exec(process.env.FROM?fs.readFileSync(process.env.FROM,'utf8'):sql);export const code=r.at(-1).rows[0]['YOUR HOST CODE']??(await db.query('select host_code c from game.settings')).rows[0].c;fs.writeFileSync('dev/.host-code',code);
const T={svg:'image/svg+xml',html:'text/html',js:'text/javascript',css:'text/css'},h={'access-control-allow-origin':'*','access-control-allow-headers':'*'};
let chain=Promise.resolve();
http.createServer((q,s)=>{const u=new URL(q.url,'http://x');if(q.method=='OPTIONS'){s.writeHead(204,h);return s.end()}
if(u.pathname=='/upgrade')return chain=chain.then(async()=>{await db.exec('reset role');const r=await db.exec(sql);s.end(r.at(-1).rows[0]['YOUR HOST CODE'])});
if(u.pathname.startsWith('/rest/v1/rpc/')){let b='';q.on('data',d=>b+=d);q.on('end',()=>{chain=chain.then(async()=>{const a=b?JSON.parse(b):{},k=Object.keys(a),f=u.pathname.split('/').pop();
try{await db.exec('set role anon');const r=await db.query(`select public.${f}(${k.map((x,i)=>`${x}=>$${i+1}${/items|prizes|gifts|ids/.test(x)?'::jsonb':''}`)}) r`,k.map(x=>a[x]));s.writeHead(200,{...h,'content-type':'application/json'});s.end(JSON.stringify(r.rows[0].r===''?null:r.rows[0].r))}
catch(e){s.writeHead(400,{...h,'content-type':'application/json'});s.end(JSON.stringify({message:e.message,code:'P0001'}))}})});return}
let p=u.pathname=='/'?'/index.html':u.pathname;if(p=='/config.js'){s.writeHead(200,{'content-type':T.js});return s.end("window.CFG={url:'http://localhost:3333',key:'local'}")}
if(!/\.\w+$/.test(p))p+=fs.existsSync('public'+p+'/index.html')?'/index.html':'.html';try{const f=fs.readFileSync('public'+p);s.writeHead(200,{'content-type':(T[p.split('.').pop()]||'text/plain')+';charset=utf-8'});s.end(f)}catch{s.writeHead(404);s.end()}}).listen(3333,()=>console.log('ready',code));
