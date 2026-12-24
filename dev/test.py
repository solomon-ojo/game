# Plays a whole game with four pretend phones. Needs: npm install, pip install playwright, Google Chrome.
import subprocess,time,os
os.makedirs('dev/shots',exist_ok=True)
from playwright.sync_api import sync_playwright as P
sv=subprocess.Popen(['node','dev/server.mjs']);time.sleep(5);code=open('dev/.host-code').read();U='http://localhost:3333';er=[]
try:
 with P() as p:
  b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
  def pg(path,w,h):
    c=b.new_context(viewport={'width':w,'height':h});x=c.new_page();x.set_default_timeout(12000);x.on('pageerror',lambda e:er.append(path+str(e)));x.goto(U+path);return x
  e=pg('/edit',1000,800);e.fill('#hc',code);e.click('#lf button');e.wait_for_selector('[data-g="0"]')
  e.click('[data-g="0"] [data-save]');e.wait_for_timeout(400);print('edit save:',e.inner_text('[data-g="0"] [role=status]'));e.screenshot(path='dev/shots/s_edit.png')
  h=pg('/host',1200,760);h.fill('#hc','WRONG');h.click('#lf button');h.wait_for_timeout(400);print('bad code:',h.inner_text('.err >> nth=0'));h.fill('#hc',code);h.click('#lf button')
  names=['Ada','Ben','<b>Chi','Ada'];ps=[]
  for n in names:
    x=pg('/',390,760);x.fill('#nm',n);x.click('#jf button');x.wait_for_selector("text=You're in");ps.append(x)
  h.wait_for_timeout(2800);h.screenshot(path='dev/shots/s_lobby.png')
  h.click('#go');cnt=[6,9,6];key={'quiz':[1,2,0,3,0,1],'em':[2,0,1,3,1,0,2,3,1],'ca':[1,0,3,2,0,2]}
  for gi,(k,ans) in enumerate(key.items()):
    for qi,a in enumerate(ans):
      h.wait_for_selector('#go:has-text("Start the clock")');h.click('#go')
      for i,x in enumerate(ps):
        if gi==0 and qi==1 and i==3:continue   # one person never answers: clock must finish by itself
        x.wait_for_selector('.opts button:not([disabled])');r=a if (i==0 or (i==1 and qi<4) or (i==2 and qi<2)) else (a+1)%4
        x.click(f'[data-i="{r}"]')
      if gi==0 and qi==0:
        pass
      if gi==0 and qi==1:h.wait_for_timeout(300);h.screenshot(path='dev/shots/s_open.png');ps[3].screenshot(path='dev/shots/s_popen.png');t=time.time()
      h.wait_for_selector('.opts .yes',timeout=25000)
      if gi==0 and qi==1:print('auto reveal after',round(time.time()-t,1),'s')
      if gi==1 and qi==1:h.screenshot(path='dev/shots/s_reveal.png');ps[0].wait_for_selector('text=Correct');ps[0].screenshot(path='dev/shots/s_prev.png')
      h.click('#go')
    h.wait_for_selector('.board');print('board:',h.inner_text('#app').replace('\n',' '));
    if gi==1:h.screenshot(path='dev/shots/s_board.png')
    h.click('#go')
  for i in range(3):
    h.wait_for_selector('text=press SPIN');nm=h.inner_text('#wt');x=ps[i]
    other=ps[3];x.wait_for_selector('#sp:not([hidden])');print(nm,'| others see button:',other.is_visible('#sp'))
    if i==0:x.screenshot(path='dev/shots/s_pspin.png')
    x.click('#sp') if i<2 else h.click('#go')
    h.wait_for_selector('#go:not([disabled]):has-text("'+('Finish' if i==2 else 'Next winner')+'")',timeout=15000)
    under=h.evaluate("""()=>{const s=document.querySelector('.wheel'),q=s.getBoundingClientRect(),k=q.width/430;const e=document.elementFromPoint(q.left+215*k,q.top+(262-120)*k),d=s.querySelector('.disc');const g=e.closest('g:not(.disc)');return (g&&d.contains(g)?g:d.querySelectorAll('g')[[...d.querySelectorAll('path')].indexOf(e)])?.textContent}""")
    print('  ',h.inner_text('#wt'),'| pointer on:',under)
    if i==1:h.screenshot(path='dev/shots/s_wheel.png')
    h.click('#go')
  h.wait_for_timeout(1800);print('done:',h.inner_text('#app').replace('\n',' '));print('Ada phone:',ps[0].inner_text('#app').replace('\n',' '))
  st=ps[1].request.post(U+'/rest/v1/rpc/game_state',data={}).json();print('v',st['v'])
  r=ps[1].request.post(U+'/rest/v1/rpc/host_next',data={'p_key':'nope','p_v':st['v']});print('player tries host:',r.status)
  h.click('#reset');h.click('#reset');h.wait_for_selector('text=Join the games');ps[0].wait_for_selector('#nm');print('reset ok; errors',er)
finally: sv.kill()
