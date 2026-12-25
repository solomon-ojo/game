# Phones whose live connection says "connected" but never delivers anything, and phones with a slow network.
import subprocess,time
from playwright.sync_api import sync_playwright as P
sv=subprocess.Popen(['node','dev/server.mjs']);time.sleep(6);code=open('dev/.host-code').read();U='http://localhost:3333'
stub=open('public/supabase.js').read()+"\n{const c=supabase.createClient;Object.defineProperty(window,'supabase',{value:{...supabase,createClient:(...a)=>{const s=c(...a);s.channel=()=>({on(){return this},subscribe(f){setTimeout(()=>f('SUBSCRIBED'),50);return this}});return s}}})}"
try:
 with P() as pw:
  b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
  def pg(path,slow=0):
    c=b.new_context(viewport={'width':390,'height':760});x=c.new_page();x.set_default_timeout(12000)
    x.route('**/supabase.js',lambda r:r.fulfill(body=stub,content_type='text/javascript'))
    if slow:x.route('**/my_status',lambda r:(time.sleep(0),r.continue_())[1])
    x.goto(U+path);return x
  h=pg('/host');h.fill('#hc',code);h.click('#lf button');ps=[pg('/') for _ in range(3)]
  for i,x in enumerate(ps):x.fill('#nm',f'P{i}');x.click('#jf button');x.wait_for_selector("text=You're in")
  h.wait_for_selector('.gm');h.click('[data-g="quiz"] [data-a="start"]');seen=0;tot=0;left=[]
  for q in range(6):
    h.wait_for_selector('#go:has-text("Start the clock")');time.sleep(1.3+q*.35);h.click('#go')
    for x in ps:x.evaluate("()=>{window.__s=null;const t=setInterval(()=>{const c=document.getElementById('cd');if(c){window.__s=c.textContent||'3';clearInterval(t)}if(document.querySelector('.opts')&&!c)clearInterval(t)},20)}")
    h.wait_for_selector('.opts',timeout=9000);time.sleep(.2)
    for x in ps:s=x.evaluate('window.__s');tot+=1;seen+=s is not None;left.append(s)
    h.click('#go');h.wait_for_selector('.opts .yes');h.click('#go')
  print(f'countdown seen on {seen} of {tot} phone questions',left)
finally: sv.kill()
