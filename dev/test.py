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
    s=rpc('host_setup',{'p_key':code});ok('questions kept',[q['prompt'] for r in s['rounds'] for q in r['questions']]==[q['prompt'] for r in old['rounds'] for q in r['questions']]);ok('one list of 8 gifts',len(s['gifts'])==8,s['gifts'])
    ps=[x]
  else:
    h=pg(hc,'/host');h.fill('#hc','WRONG');h.click('#lf button');h.wait_for_selector('text=not right');h.fill('#hc',code);h.click('#lf button');ps=[]
  for n,c in list(zip(['Ada','Ben','<b>Chi','Dan'],pc))[len(ps):]:
    x=pg(c,'/');x.fill('#nm',n);x.click('#jf button');x.wait_for_selector("text=You're in");ps.append(x)
  e=pg(hc,'/edit#gifts');e.wait_for_selector('#gifts [data-place] input');ok('gifts are in one place only',len(e.query_selector_all('[data-place]'))==1);e.locator('#gifts input').nth(0).fill('Giant teddy');e.click('#gifts [data-more]');e.locator('#gifts input').last.fill('Giant teddy');e.click('#gifts [data-savegifts]');e.wait_for_selector('#gifts >> text=Saved');e.click('#carols [data-save]');e.wait_for_selector('#carols >> text=Saved');shot(e,'edit')
  api.get(U+'/upgrade');S=rpc('host_setup',{'p_key':code});GF=S['gifts'];ok('running setup.sql again keeps edits',GF[0]=='Giant teddy' and GF[-1]=='Giant teddy' and len(GF)==9,GF);e.close()
  h.wait_for_selector('.gm');h.wait_for_timeout(2700);shot(h,'dash0')
  ans={r['game']:[q['correct'] for q in r['questions']] for r in S['rounds']};won=[]
  def typed(qi,order,N):
    q=S['rounds'][1]['questions'][qi];A=q['choices'][q['correct']]
    for rank,i in enumerate(order):
      x=ps[i];x.wait_for_selector('#ti');good=qi<N-rank;w=(A if rank!=1 else A.lower().replace(' ','  ')+'!') if good else 'no idea'
      if qi==3 and rank==3:x.fill('#ti','typed but not sent');continue   # never presses Send
      if qi==4 and rank==3:continue                                      # sends nothing
      x.type('#ti',w[:3]);x.wait_for_timeout(120);v=x.input_value('#ti');x.fill('#ti',w);x.press('#ti','Enter');x.wait_for_selector('text=Answer sent')
      if v!=w[:3]:ok('typing is not interrupted',False,v)
    h.wait_for_selector('#ck .ag',timeout=33000);
    if qi in(3,4):h.wait_for_timeout(1700)
    ck=h.inner_text('#ck')
    if qi==0:
      ok('same answers are grouped',len(h.query_selector_all('.ag'))==1 and len(h.query_selector_all('.an'))==4,ck.replace(chr(10),' ')[:150]);ps[1].wait_for_selector('text=being checked');ok('phones wait, without the answer',A not in json.dumps(rpc('game_state')))
      h.click('.hd_');ok('names can be hidden on a shared screen','Ada' not in h.inner_text('#ck'));h.click('#ck [data-hide]')
    if qi==3:ok('time up: what was typed is sent by itself','typed but not sent' in ck)
    if qi==4:ok('no answer: not on the list','Dan' not in ck)
    if qi==7:shot(h,'check')
    if qi==1:   # one name at a time
      for b in h.query_selector_all('.an'):
        nm=b.inner_text()
      for k in range(4):h.locator('.an').nth(k).click()
    else:h.locator('.at',has_text=A).first.click()
    exp=[i for rank,i in enumerate(order) if qi<N-rank and not(qi in(3,4) and rank==3)];h.click('#go');h.wait_for_selector('.right')
    if qi==1:
      h.click('#alt');h.wait_for_selector('.an[aria-pressed="true"]');ok('marks can be changed',len(h.query_selector_all('.an[aria-pressed="true"]'))==4);h.click('#go');h.wait_for_selector('.right')
    for i in range(4):ps[i].wait_for_selector('.rescard')
    got=[i for i in range(4) if 'Correct' in ps[i].inner_text('h1')];sent=3 if qi==4 else 4
    if got!=sorted(exp) or f'{round(len(exp)*100/sent)}%' not in h.inner_text('.res') or f'{round(len(exp)*100/sent)}%' not in ps[0].inner_text('.res'):ok(f'typed {qi+1}',False,(got,exp,h.inner_text('.res')))
    if qi==0:h.wait_for_selector('#fast:not(:empty)');ok('fastest right answers shown',h.inner_text('#fast').startswith('Fastest: 1st '),h.inner_text('#fast'))
    if qi==7:shot(h,'typed');shot(ps[3],'p_typed')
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
        d=rpc('game_state');h.wait_for_selector('#secs');late=rpc('game_state')['now']-d['data']['starts'];ok('question and clock appear together',0<=late<600 and h.is_visible('#secs'),f'{late}ms after the start; clock {h.inner_text("#secs")}')
      if rejoin and qi==1:
        i=order[0];ps[i].close();ps[i]=pg(pc[i],'/');ps[i].wait_for_selector('#ti');ok('closed and reopened mid-question: straight back in',ps[i].inner_text('.top b').startswith('Ada'))
      if qi==0 and g=='emojis':
        d=json.dumps(rpc('game_state'));right=S['rounds'][1]['questions'][0];ok('typed question hides the answer and the options','"correct"' not in d and '"score"' not in d and not any(c in d for c in right['choices']));ps[order[0]].wait_for_selector('#ti');
      if g=='emojis':
        typed(qi,order,len(ans[g]))
        if stop and qi+1==stop:h.click('#end');break
        h.click('#go');continue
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
  st=json.dumps(rpc('game_state')['data']);ok('no scores and only the winner sent to phones','score' not in st and 'Dan' not in st and 'Ben' not in st)
  ok('leaderboard needs the host code','message' in rpc('host_board',{'p_key':'x','p_game':'quiz'}))
  ok('only the winner is told to spin',['wheel' in x.inner_text('#app') for x in ps]==[True,False,False,False])
  h.wait_for_selector('#pod .a3');L=h.inner_text('#bd');ok('leaderboard says 1st place, not wheel','1st place' in L and 'wheel' not in L,L.replace('\n',' ')[:90])
  h.reload();h.wait_for_selector('#pod .a3');ok('refresh on the results screen: spin button still there',h.inner_text('#go')=='Spin for Ada');shot(h,'finish')
  def spin(g,who,phone=True):
    h.wait_for_selector('#wt:has-text("press SPIN")');x=ps[who];only=True
    if phone:x.wait_for_selector('#sp:not([hidden])');only=[i for i,q in enumerate(ps) if q.is_visible('#sp')]==[who];x.click('#sp')
    else:h.click('#go')
    h.wait_for_selector('#go:not([disabled]):has-text("Back to the dashboard")',timeout=15000);w=h.inner_text('#wt');ok(f'{g}: one wheel, winner only',only and any(w.endswith(p+'!') for p in GF),w);won.append(next(p for p in GF if w.endswith(p+'!')));V=rpc('host_view',{'p_key':code});ok('gift stays on the wheel after one win',V['left']==[p for p in GF if won.count(p)<2*GF.count(p)],len(V['left']));shot(h,'wheel');h.click('#go')
  ok('SPIN on the winner phone and the host screen at once',[x.is_visible('#sp') for x in ps]==[True,False,False,False] and h.is_visible('#go'));shot(ps[0],'p_win')
  ps[0].click('#sp');h.wait_for_selector('#go:not([disabled]):has-text("Back to the dashboard")',timeout=15000);w=h.inner_text('#wt');ps[2].wait_for_selector(f'#wt:has-text("Ada won")');ok('winner spins straight from the results',w.startswith('Ada won'),w);won.append(next(p for p in GF if w.endswith(p+'!')));h.click('#go')
  h.wait_for_selector('[data-g="emojis"] li');shot(h,'dash1');ok('dashboard shows the winner',len(h.query_selector_all('[data-g="emojis"] li'))==1 and not h.is_visible('[data-g="emojis"] [data-a="wheel"]'),h.inner_text('[data-g="emojis"] ul'))
  ps[0].wait_for_selector('.mine');ok('winner sees own gift','You won:' in ps[0].inner_text('.mine') and 'You won' not in ps[1].inner_text('#app'))
  play('carols',[0,1,2,3],stop=2);ok('same person can win again',h.inner_text('h1')=='Ada wins!')
  h.click('#home');h.wait_for_selector('.gm');h.click('[data-g="carols"] [data-a="wheel"]');h.wait_for_selector('#wt:has-text("Ada, press")');ok('spin later from the dashboard',True);h.click('#alt');h.wait_for_selector('#wt:has-text("Ben, press")');ok('skip goes to 2nd place',True);spin('carols',1,phone=False)
  h.wait_for_selector('.gm')
  h.click('[data-v="oral"]');h.wait_for_selector('#of');h.locator('[data-o]',has_text='Dan').click();h.wait_for_selector('#wt:has-text("Dan, press")');ps[3].wait_for_selector('#sp:not([hidden])');ok('wheel only: chosen player and host can both spin',[x.is_visible('#sp') for x in ps]==[False,False,False,True] and h.inner_text('#go')=='Spin for Dan');shot(h,'oral')
  ps[3].click('#sp');h.wait_for_selector('#go:not([disabled]):has-text("Back to")',timeout=15000);w=h.inner_text('#wt');won.append(next(p for p in GF if w.endswith(p+'!')));ok('wheel only: gift for a player',w.startswith('Dan won'),w)
  h.click('#alt');h.wait_for_selector('#of');h.fill('#on','Sister <i>Joy');h.press('#on','Enter');h.wait_for_selector('#wt:has-text("Sister")');ps[1].wait_for_selector('text=is about to spin');h.click('#go');h.wait_for_selector('#go:not([disabled]):has-text("Back to")',timeout=15000);w=h.inner_text('#wt');won.append(next(p for p in GF if w.endswith(p+'!')));ok('wheel only: any typed name, spun by the host',w.startswith('Sister <i>Joy won'),w)
  h.click('#alt');h.wait_for_selector('#of');h.fill('#on',' ben ');h.press('#on','Enter');ps[1].wait_for_selector('#sp:not([hidden])');ok('typed name of a player: SPIN on their phone','Ben, press' in h.inner_text('#wt'));h.click('#home');h.wait_for_selector('.gm')
  h.click('[data-v="oral"]');h.wait_for_selector('#of');h.fill('#on','Grace');h.press('#on','Enter');h.wait_for_selector('text=To spin on your own phone');shot(h,'oral2');z=pg(ctx(390,760),'/');z.fill('#nm','grace');z.click('#jf button');z.wait_for_selector('#sp:not([hidden])');h.wait_for_selector('#wt:has-text("press SPIN")');z.click('#sp');h.wait_for_selector('#go:not([disabled]):has-text("Back to")',timeout=15000);w=h.inner_text('#wt');won.append(next(p for p in GF if w.endswith(p+'!')));ok('joins after the name is typed, then spins',w.startswith('grace won') and 'You won' in z.inner_text('#wt'),w);rpc('host_kick',{'p_key':code,'p_id':next(x['id'] for x in rpc('host_view',{'p_key':code})['names'] if x['name']=='grace')});z.close()
  h.click('#alt');h.wait_for_selector('#of');h.click('#of button');h.wait_for_selector('#wt:has-text("get ready")');ok('wheel only: no name needed',h.inner_text('#go')=='Spin');h.click('#home');h.wait_for_selector('.gm');L=h.locator('.gm',has_text='questions you ask').inner_text();ok('dashboard lists who won what',L.count('won')==3 and 'Our winner' not in L,L.replace(chr(10),' | '));shot(h,'dash2')
  V=rpc('host_view',{'p_key':code});ok('those gifts count too',V['left']==[p for p in GF if won.count(p)<2*GF.count(p)]);ps[3].wait_for_selector('.mine');ok('player sees the gift',"You won" in ps[3].inner_text('.mine'))
  play('quiz',[0,1,2,3],stop=2);ok('and three times',h.inner_text('h1')=='Ada wins!');h.click('#home');h.wait_for_selector('.gm')
  h.click('[data-g="quiz"] [data-v]');h.wait_for_selector('.all li');shot(h,'board');ok('leaderboard shows everyone',len(h.query_selector_all('.all li'))==4);h.click('#home')
  B=rpc('host_board',{'p_key':code,'p_game':'quiz'});ok('speed decides between equal right answers',[r['correct'] for r in B]==[2,2,2,2] and [r['ms'] for r in B]==sorted(r['ms'] for r in B),[(r['name'],r['correct'],r['score'],r['ms']) for r in B])
  for g in ['quiz','emojis','carols']:
    c=f'[data-g="{g}"] ';h.click(c+'[data-again]');h.wait_for_selector(c+'[data-cancel]')
    if g=='quiz':shot(h,'again');h.click(c+'[data-cancel]');h.wait_for_selector(c+'[data-again]');ok('cancel keeps the scores',len(rpc('host_board',{'p_key':code,'p_game':g}))==4);h.click(c+'[data-again]')
    h.click(c+'[data-a="start"]');h.wait_for_selector('#go:has-text("Start the clock")');T=h.inner_text('.top h2');h.click('#go');h.wait_for_selector('#secs');ps[0].wait_for_selector('.opts button, #ti');ok('play again opens the game: '+T,'1 of' in h.inner_text('.top') and rpc('host_board',{'p_key':code,'p_game':g})==[])
    if g!='carols':h.click('#end');h.wait_for_selector('text=No winner this time');h.click('#go');h.wait_for_selector('.gm')
  h.click('#end');h.wait_for_selector('text=No winner this time');h.click('#go')
  h.wait_for_selector('.gm');h.click('text=Show the join screen');h.wait_for_selector('#qr svg');h.click('#home');h.click('text=Say goodbye');ps[0].wait_for_selector('text=Merry Christmas');ok('goodbye',True,ps[0].inner_text('#app').replace('\n',' '))
  W=rpc('host_winners',{'p_key':code});ok('every gift is in the winners list',[x['prize'] for x in W if x['prize']]==won,len(W))
  h.wait_for_selector('.gm');h.click('#reset');h.click('#reset');ps[0].wait_for_selector('#nm');ok('start over',True);h.wait_for_selector('.gm');h.click('[data-v="log"]');h.wait_for_selector('#lg li');ok('winners list survives Start over',len(h.query_selector_all('#lg li'))==len(W) and 'Dan' in h.inner_text('#lg'));shot(h,'log')
  hc.grant_permissions(['clipboard-read','clipboard-write'],origin=U);h.click('#cp');h.wait_for_selector('#cp:has-text("Copied")');C=h.evaluate('navigator.clipboard.readText()');ok('copy',C.count(chr(10))==len(W)-1,C.split(chr(10))[0]);d=h.locator('[data-un]').first;d.click();d.click();h.wait_for_function(f"document.querySelectorAll('#lg li').length=={len(W)-1}");ok('one can be removed',True);ok('list needs the host code','message' in rpc('host_winners',{'p_key':'x'}) and 'message' in rpc('host_unlog',{'p_key':'x','p_id':1}));ok('no page errors',not er,er)
finally: sv.kill()
