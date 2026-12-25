# Plays the games with pretend phones. Needs: npm install, pip install playwright, Google Chrome.
# FROM=path/to/previous-setup.sql also checks updating a running site.
import subprocess,time,os,json
from playwright.sync_api import sync_playwright as P
os.makedirs('dev/shots',exist_ok=True)
sv=subprocess.Popen(['node','dev/server.mjs']);time.sleep(6);code=open('dev/.host-code').read();U='http://localhost:3333';er=[]
def shot(p,n):p.screenshot(path=f'dev/shots/{n}.png')
def ok(n,c,x=''):print(('ok   ' if c else 'FAIL ')+n,x)
try:
 with P() as pw:
  b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
  def ctx(w,h):return b.new_context(viewport={'width':w,'height':h})
  def pg(c,path):
    x=c.new_page();x.set_default_timeout(12000);x.on('pageerror',lambda e:er.append(path+' '+str(e)));x.goto(U+path);return x
  api=ctx(100,100).request
  def rpc(f,d={}):
    r=api.post(U+'/rest/v1/rpc/'+f,data=d);return r.json()
  hc=ctx(1240,820);pc=[ctx(390,760) for _ in range(4)]
  if os.environ.get('FROM'):
    x=pg(pc[0],'/');x.wait_for_url('**/old');x.fill('#nm','Ada');x.click('#jf button');x.wait_for_selector("text=You're in");ok('before the update: old version still works',True)
    h=pg(hc,'/host');h.wait_for_url('**/old/host');h.fill('#hc',code);h.click('#lf button');h.wait_for_selector('.gm');ok('before the update: old dashboard works',True)
    old=rpc('host_setup',{'p_key':code});new=api.get(U+'/upgrade').text();ok('host code kept',new==code)
    ps=[x];x.wait_for_url(U+'/');x.wait_for_selector("text=You're in, Ada");ok('open player page moved over, name kept',True)
    h.wait_for_url(U+'/host');h.wait_for_selector('text=Games dashboard');ok('open host page moved over',True)
    s=rpc('host_setup',{'p_key':code});ok('questions kept',[q['prompt'] for r in s['rounds'] for q in r['questions']]==[q['prompt'] for r in old['rounds'] for q in r['questions']]);ok('old prizes become the 1st place prizes',[r['prizes']['1'] for r in s['rounds']]==[r['prizes'] for r in old['rounds']]);ok('no gift is on two wheels of a game',all(len(set(sum(r['prizes'].values(),[])))==len(sum(r['prizes'].values(),[])) for r in s['rounds']),s['rounds'][0]['prizes'])
    ps=[x]
  else:
    h=pg(hc,'/host');h.fill('#hc','WRONG');h.click('#lf button');h.wait_for_selector('text=not right');h.fill('#hc',code);h.click('#lf button');ps=[]
  for n,c in list(zip(['Ada','Ben','<b>Chi','Dan'],pc))[len(ps):]:
    x=pg(c,'/');x.fill('#nm',n);x.click('#jf button');x.wait_for_selector("text=You're in");ps.append(x)
  e=pg(hc,'/edit#carols');e.wait_for_selector('#carols [data-prize]');e.locator('#carols [data-place="1"] input').nth(0).fill('Giant teddy');[x.fill('') for x in e.locator('#carols [data-place="3"] input').all()];e.click('#carols [data-more="2"]');e.locator('#carols [data-place="2"] input').last.fill('Scarf');e.click('#carols [data-save]');e.wait_for_selector('#carols >> text=Saved');shot(e,'edit')
  api.get(U+'/upgrade');S=rpc('host_setup',{'p_key':code});ok('running setup.sql again keeps edits',S['rounds'][2]['prizes']['1'][0]=='Giant teddy' and S['rounds'][2]['prizes']['2'][-1]=='Scarf' and S['rounds'][2]['prizes']['3']==[],S['rounds'][2]['prizes']);e.close()
  h.wait_for_selector('.gm');h.wait_for_timeout(2700);shot(h,'dash0')
  ans={r['game']:[q['correct'] for q in r['questions']] for r in S['rounds']};pr={r['game']:r['prizes'] for r in S['rounds']}
  def play(g,order,stop=None,rejoin=False):
    h.click(f'[data-g="{g}"] [data-a="start"]')
    for qi,a in enumerate(ans[g]):
      h.wait_for_selector('#go:has-text("Start the clock")')
      if qi==0:
        d=rpc('game_state')['data'];pt=ps[order[1]].wait_for_selector('.card').inner_text();ok('question hidden until the clock starts','prompt' not in d and 'choices' not in d and 'Ready?' in pt and 'Ready?' in h.inner_text('.card'),pt.replace(chr(10),' '))
      h.click('#go')
      if qi==0:
        h.wait_for_selector('#cd');ps[order[1]].wait_for_selector('#cd');
        if g=='quiz':shot(ps[order[1]],'p_count')
        d=rpc('game_state');h.wait_for_selector('.opts');late=rpc('game_state')['now']-d['data']['starts'];ok('question and clock appear together',0<=late<600 and h.is_visible('#secs'),f'{late}ms after the start; clock {h.inner_text("#secs")}')
      if rejoin and qi==1:
        i=order[0];ps[i].close();ps[i]=pg(pc[i],'/');ps[i].wait_for_selector('.opts button:not([disabled])');ok('closed and reopened mid-question: straight back in',ps[i].inner_text('.top b').startswith('Ada'))
      if qi==0 and g=='emojis':
        d=json.dumps(rpc('game_state'));ok('running question hides the answer','"correct"' not in d and '"score"' not in d);ps[order[0]].wait_for_selector('.opts button');
      for rank,i in enumerate(order):
        x=ps[i];x.wait_for_selector('.opts button:not([disabled])');n=len(x.query_selector_all('.opts button'));x.click(f'[data-i="{a if qi<len(ans[g])-rank else (a+1)%n}"]')
      t=time.time();h.wait_for_selector('.opts .yes',timeout=25000)
      R=rpc('game_state')['data'];hp=[x.inner_text() for x in h.query_selector_all('.res em')];ps[0].wait_for_selector('.res em');pp=[x.inner_text() for x in ps[0].query_selector_all('.res em')]
      if not(hp==pp and sum(int(x[:-1]) for x in hp)==100 and int(hp[R['correct']][:-1])==round(100*R['counts'][R['correct']]/sum(R['counts']))):ok('percentages',False,(hp,pp,R['counts']))
      if qi==len(ans[g])-1:
        T=h.inner_text('#app')+ps[0].inner_text('.rescard');ok('percentages on both screens, no names',not any(n in T for n in ['Ben','Dan','Chi']),(R['counts'],hp));shot(h,'pct');shot(ps[1],'p_pct')
        time.sleep(7);ok('results stay until the host moves on',h.is_visible('.res') and ps[1].is_visible('.res'))
      if qi==0:print('     clock stopped',round(time.time()-t,1),'s after the last answer')
      if stop and qi+1==stop:h.click('#end');break
      h.click('#go')
    h.wait_for_selector('.all li')
  play('emojis',[0,1,2,3],rejoin=True);ok('emoji game played first',True,h.inner_text('h1'));shot(h,'finish')
  for i,x in enumerate(ps):x.wait_for_selector('h1:has-text("You ")')
  t=[x.inner_text('#app').replace('\n',' ') for x in ps];ok('own position only',all(f'{p}' in t[i] for i,p in [(1,'2nd'),(2,'3rd'),(3,'4th')]) and 'Ada' not in t[1]+t[2]+t[3],t);shot(ps[1],'p_finish')
  st=json.dumps(rpc('game_state')['data']);ok('no scores and no 4th place sent to phones','score' not in st and 'Dan' not in st)
  ok('leaderboard needs the host code','message' in rpc('host_board',{'p_key':'x','p_game':'quiz'}))
  ok('top three told they can spin',['wheel' in x.inner_text('#app') for x in ps]==[True,True,True,False])
  def spin(g,who,place,last,phone=True):
    h.wait_for_selector(f'#wt:has-text("press SPIN")');head=h.inner_text('h2');nm=h.inner_text('#wt');x=ps[who]
    if phone:
      x.wait_for_selector('#sp:not([hidden])');only=[i for i,q in enumerate(ps) if q.is_visible('#sp')]==[who]
      if place==2:shot(x,'p_spin')
      x.click('#sp')
    else:h.click('#go');only=True
    h.wait_for_selector('#go:not([disabled]):has-text("'+('Back to the dashboard' if last else 'Next')+'")',timeout=15000);w=h.inner_text('#wt')
    ok(f'{g}: place {place} spins its own wheel',f'{place}' in head and only and any(w.endswith(p+'!') for p in pr[g][str(place)]),f'{head} | {w}')
    if place==1:shot(h,'wheel')
    h.click('#go')
  h.click('#go');spin('emojis',2,3,False);spin('emojis',1,2,False);spin('emojis',0,1,True)
  h.wait_for_selector('[data-g="emojis"] li');shot(h,'dash1');ok('dashboard lists all three',len(h.query_selector_all('[data-g="emojis"] li'))==3 and not h.is_visible('[data-g="emojis"] [data-a="wheel"]'),h.inner_text('[data-g="emojis"] ul').replace('\n',' | '))
  ps[2].wait_for_selector('.mine');ok('3rd place sees own prize','You won:' in ps[2].inner_text('.mine'),ps[2].inner_text('.mine').replace('\n',' | '))
  play('carols',[0,1,2,3],stop=2);ok('same person can win again',h.inner_text('h1')=='Ada wins!');ok('no prizes for 3rd means no 3rd wheel','(2)' in h.inner_text('#go'),h.inner_text('#go'))
  h.click('#home');h.wait_for_selector('.gm');h.click('[data-g="carols"] [data-a="wheel"]');h.wait_for_selector('#wt:has-text("Ben, press")');h.click('#alt');h.wait_for_selector('#wt:has-text("Dan, press")');ok('skip: next best player without a place takes over',True)
  h.click('#alt');h.wait_for_selector('.pod');ok('nobody left for that place: wheel dropped',h.inner_text('#go')=='Spin the last wheel',h.inner_text('#go'));h.click('#go');spin('carols',0,1,True,phone=False)
  h.wait_for_selector('.gm');play('quiz',[0,1,2,3],stop=2);ok('and three times',h.inner_text('h1')=='Ada wins!');h.click('#home');h.wait_for_selector('.gm')
  h.click('[data-g="quiz"] [data-v]');h.wait_for_selector('.all li');shot(h,'board');ok('leaderboard shows everyone',len(h.query_selector_all('.all li'))==4);h.click('#home')
  B=rpc('host_board',{'p_key':code,'p_game':'quiz'});ok('speed decides between equal right answers',[r['correct'] for r in B]==[2,2,2,2] and [r['ms'] for r in B]==sorted(r['ms'] for r in B),[(r['name'],r['correct'],r['score'],r['ms']) for r in B])
  for g in ['quiz','emojis','carols']:
    c=f'[data-g="{g}"] ';h.click(c+'[data-again]');h.wait_for_selector(c+'[data-cancel]')
    if g=='quiz':shot(h,'again');h.click(c+'[data-cancel]');h.wait_for_selector(c+'[data-again]');ok('cancel keeps the scores',len(rpc('host_board',{'p_key':code,'p_game':g}))==4);h.click(c+'[data-again]')
    h.click(c+'[data-a="start"]');h.wait_for_selector('#go:has-text("Start the clock")');T=h.inner_text('.top h2');h.click('#go');h.wait_for_selector('.opts');ps[0].wait_for_selector('.opts button');ok('play again opens the game: '+T,'1 of' in h.inner_text('.top') and rpc('host_board',{'p_key':code,'p_game':g})==[])
    if g!='carols':h.click('#end');h.wait_for_selector('text=No winners this time');h.click('#go');h.wait_for_selector('.gm')
  h.click('#end');h.wait_for_selector('text=No winners this time');h.click('#go')
  h.wait_for_selector('.gm');h.click('text=Show the join screen');h.wait_for_selector('#qr svg');h.click('#home');h.click('text=Say goodbye');ps[0].wait_for_selector('text=Merry Christmas');ok('goodbye',True,ps[0].inner_text('#app').replace('\n',' '))
  h.wait_for_selector('.gm');h.click('#reset');h.click('#reset');ps[0].wait_for_selector('#nm');ok('start over',True);ok('no page errors',not er,er)
finally: sv.kill()
