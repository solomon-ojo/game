-- Christmas games: paste all of this into Supabase > SQL Editor > New query, then press Run.
-- The last line prints your HOST CODE. Run it again after an update: your questions, gifts and host code are kept.

create schema if not exists game;
revoke all on schema game from public, anon, authenticated;

create table if not exists public.live_state(
  id int primary key check (id = 1), v bigint not null default 1, data jsonb not null);
create table if not exists game.settings(id int primary key check (id = 1), host_code text not null);
create table if not exists game.rounds(game text primary key, pos int not null, title text not null, kind text not null);
create table if not exists game.questions(game text references game.rounds, n int, prompt text not null, choices jsonb not null,
  correct int not null, note text not null default '', secs int not null default 15, primary key (game, n));
create table if not exists game.players(id uuid primary key default gen_random_uuid(), token uuid not null unique default gen_random_uuid(),
  name text not null, joined timestamptz not null default now());
create table if not exists game.answers(player uuid references game.players on delete cascade, game text, n int, choice int not null,
  points int not null, ms int not null, primary key (player, game, n));

alter table game.rounds add column if not exists prizes jsonb not null default '[]';
alter table game.rounds add column if not exists paced boolean not null default false; -- true: the host decides when to show the answer
alter table game.questions add column if not exists image text not null default '';
alter table game.questions add column if not exists typed boolean; -- true: type the answer, false: pick an option, empty: as the game is set
alter table game.rounds add column if not exists hidden boolean not null default false; -- kept, but not shown on the dashboard
alter table game.settings add column if not exists gifts jsonb; -- one gift list for every game
alter table game.answers add column if not exists said text not null default ''; -- what the player typed

alter table public.live_state enable row level security;
alter table game.settings enable row level security;
alter table game.rounds enable row level security;
alter table game.questions enable row level security;
alter table game.players enable row level security;
alter table game.answers enable row level security;
drop policy if exists "anyone can watch" on public.live_state;
create policy "anyone can watch" on public.live_state for select to anon, authenticated using (true);
revoke all on public.live_state from anon, authenticated;
grant select on public.live_state to anon, authenticated;
do $$ begin alter publication supabase_realtime add table public.live_state; exception when duplicate_object then null; end $$;

insert into game.settings values (1, upper(substr(md5(gen_random_uuid()::text), 1, 10))) on conflict do nothing;
insert into game.rounds(game,pos,title,kind) values ('quiz',1,'Christmas story quiz','text'),('emojis',2,'Guess the emojis','emoji'),('carols',3,'Complete the carol','text') on conflict do nothing;
insert into public.live_state values (1, 1, jsonb_build_object('phase','lobby','winners','[]'::jsonb,'prizes',
 '["€10 cash","€10 Amazon gift card","€5 coffee voucher","Box of chocolates","€10 book voucher","Pick the closing song","€10 phone top-up","Christmas mug","€10 supermarket voucher","Devotional e-book","Prayer call with Pastor","Winner''s choice"]'::jsonb)) on conflict do nothing;
insert into game.questions(game,n,prompt,choices,correct,note,secs) select * from (values
 ('quiz',1,'Who was the mother of Jesus?','["Martha","Mary","Ruth","Elizabeth"]'::jsonb,1,'Luke 1:30-31',15),
 ('quiz',2,'Where was Jesus born?','["Nazareth","Jerusalem","Bethlehem","Jericho"]',2,'Matthew 2:1',15),
 ('quiz',3,'What did baby Jesus sleep in?','["A manger","A basket","A boat","A cradle"]',0,'Luke 2:7',15),
 ('quiz',4,'What did the wise men follow to find Jesus?','["A map","A river","An angel","A star"]',3,'Matthew 2:9',15),
 ('quiz',5,'Which angel told Mary she would have a son?','["Gabriel","Michael","Raphael","Samuel"]',0,'Luke 1:26-31',15),
 ('quiz',6,'Which king wanted to harm baby Jesus?','["David","Herod","Solomon","Pharaoh"]',1,'Matthew 2:13',15),
 ('emojis',1,'🤫🌃','["O Holy Night","Away in a Manger","Silent Night","The First Noel"]',2,'',15),
 ('emojis',2,'🌧️🚢🐘🦁','["Noah''s Ark","The Garden of Eden","Crossing the Red Sea","Jonah and the Whale"]',0,'',15),
 ('emojis',3,'😄👉🌍','["Go Tell It on the Mountain","Joy to the World","O Come, All Ye Faithful","Deck the Halls"]',1,'',15),
 ('emojis',4,'👨🌊🐋','["Peter Walks on Water","Jesus Calms the Storm","Noah''s Ark","Jonah and the Whale"]',3,'',15),
 ('emojis',5,'👑👑👑🎁','["King David","The Three Wise Men","King Solomon","King Herod"]',1,'',15),
 ('emojis',6,'👨🦁🦁🦁','["Daniel in the Lions'' Den","Samson and Delilah","Noah''s Ark","David and Goliath"]',0,'',15),
 ('emojis',7,'👦🥁','["Jingle Bells","We Three Kings","Little Drummer Boy","Deck the Halls"]',2,'',15),
 ('emojis',8,'👨👩🍎🐍','["Mary and Joseph","Abraham and Sarah","Samson and Delilah","Adam and Eve"]',3,'',15),
 ('emojis',9,'💡🌍','["Prince of Peace","Light of the World","Bread of Life","King of Kings"]',1,'John 8:12',15),
 ('carols',1,'Away in a manger, no crib for a…','["King","Bed","Child","Lamb"]',1,'Away in a Manger',15),
 ('carols',2,'Deck the halls with boughs of…','["Holly","Ivy","Berries","Pine"]',0,'Deck the Halls',15),
 ('carols',3,'O holy night, the stars are brightly…','["Glowing","Burning","Falling","Shining"]',3,'O Holy Night',15),
 ('carols',4,'Hark! The herald angels sing, glory to the newborn…','["Child","Son","King","Light"]',2,'Hark! The Herald Angels Sing',15),
 ('carols',5,'O come, all ye faithful, joyful and…','["Triumphant","Singing","Thankful","Radiant"]',0,'O Come, All Ye Faithful',15),
 ('carols',6,'The first Noel the angel did…','["Sing","Bring","Say","Pray"]',2,'The First Noel',15)
) as q where not exists (select 1 from game.questions);

update game.settings set gifts = '["€10 cash","10% off Pastor''s next book","€5 Amazon gift card","Free book from Pastor","€10 Amazon gift card","20% off Pastor''s next book","€5 cash","50% off Pastor''s next book"]' where gifts is null;

-- Typed games: players type the answer and the host marks who is right. Switched on once for the emojis
do $$ begin
 if not exists (select 1 from information_schema.columns where table_schema = 'game' and table_name = 'rounds' and column_name = 'typed') then
  alter table game.rounds add column typed boolean not null default false;
  update game.rounds set typed = true where game = 'emojis';
  update game.questions set secs = 30 where game = 'emojis' and secs = 15;
 end if; end $$;

-- Update from the first version: share the prizes out so each game has its own, and clear practice scores.
do $$ declare d jsonb; begin
 select data into d from public.live_state where id = 1;
 if d->>'ver' is null then
  update game.rounds r set prizes = (select coalesce(jsonb_agg(p order by o),'[]') from jsonb_array_elements(d->'prizes') with ordinality e(p,o) where (o-1) % 3 = r.pos-1);
  delete from game.answers where true;
  update public.live_state set v = v + 1, data = '{"ver":2,"phase":"lobby","results":{}}' where id = 1;
 end if; end $$;
-- Update: every game has its own list of gifts ('1' is the winner's; '2' and '3' are not used at present). Practice scores are cleared.
do $$ begin
 update game.rounds set prizes = jsonb_build_object('1',prizes,'2','[]'::jsonb,'3','[]'::jsonb) where jsonb_typeof(prizes) = 'array';
 if (select (data->>'ver')::int from public.live_state where id = 1) < 3 then
  delete from game.answers where true;
  update public.live_state set v = v + 1, data = '{"ver":3,"phase":"lobby","results":{}}' where id = 1;
 end if; end $$;
-- Winners list: every gift won is written down here by itself, and Start over does not clear it
do $$ begin
 if to_regclass('game.winners') is null then
  create table game.winners(id bigint generated always as identity primary key, at timestamptz not null default now(), game text not null, title text not null, name text not null, prize text);
  alter table game.winners enable row level security;
  -- people who have already won
  insert into game.winners(game,title,name,prize) select k, coalesce((select title from game.rounds where game = k),'Spin the wheel'), w->>'name', w->>'prize'
   from public.live_state, jsonb_each(coalesce(data->'results','{}')) e(k,r), jsonb_array_elements(coalesce(r->'winners','[]')) w where w ? 'prize';
 end if; end $$;
revoke all on game.winners from public, anon, authenticated;
create or replace function game.log_winners() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 -- a gift was just won
 insert into game.winners(game,title,name,prize) select k, coalesce((select title from game.rounds where game = k),'Spin the wheel'), w->>'name', w->>'prize'
  from jsonb_each(coalesce(new.data->'results','{}')) e(k,r), jsonb_array_elements(coalesce(r->'winners','[]')) w
  where w ? 'prize' and not exists (select 1 from jsonb_array_elements(coalesce(old.data->'results'->k->'winners','[]')) o where o->>'place' = w->>'place' and o ? 'prize');
 -- a winner who never spun is cleared: keep the name
 insert into game.winners(game,title,name,prize) select k, coalesce((select title from game.rounds where game = k),'Spin the wheel'), w->>'name', null
  from jsonb_each(coalesce(old.data->'results','{}')) e(k,r), jsonb_array_elements(coalesce(r->'winners','[]')) w
  where k <> 'wheel' and w->>'place' = '1' and not w ? 'prize' and not coalesce(new.data->'results','{}') ? k;
 return null;
end $$;
drop trigger if exists log_winners on public.live_state;
create trigger log_winners after update on public.live_state for each row execute function game.log_winners();

drop function if exists public.host_next(text,bigint,text);
drop function if exists public.host_save(text,text,jsonb);
drop function if exists game.board(jsonb);
drop function if exists game.finish(jsonb,text,jsonb);

create or replace function game.ms() returns bigint language sql volatile set search_path = '' as
$$ select floor(extract(epoch from clock_timestamp()) * 1000)::bigint $$;

create or replace function game.check_host(p_key text) returns void language plpgsql set search_path = '' as $$
begin if not exists (select 1 from game.settings where host_code = upper(trim(p_key))) then raise exception 'That host code is not right.'; end if; end $$;

-- seconds on the clock: the question's own time, plus 1 second for every 12 letters over 60 in the question and answers
create or replace function game.clock(q game.questions) returns int language sql stable set search_path = '' as $$
 select case when coalesce(q.typed, r.typed) then q.secs else least(90, q.secs + greatest(0, ceil((case when q.prompt !~ '[A-Za-z]' then 0 else char_length(q.prompt) end
  + (select sum(char_length(c)) from jsonb_array_elements_text(q.choices) c) - 60) / 12.0)::int)) end from game.rounds r where r.game = q.game $$;

-- everyone who answered in one game, best first. Quick right answers earn more points; equal points go to
-- the player with the shorter total time on right answers (ms = thousandths of a second)
drop function if exists game.ranking(text);
create or replace function game.ranking(g text) returns table(id uuid, name text, score bigint, correct bigint, ms bigint, pos bigint) language sql stable set search_path = '' as $$
 select p.id, p.name, sum(a.points), count(*) filter (where a.points > 0), coalesce(sum(a.ms) filter (where a.points > 0), 0),
  row_number() over (order by sum(a.points) desc, coalesce(sum(a.ms) filter (where a.points > 0), 0), p.joined)
 from game.answers a join game.players p on p.id = a.player where a.game = g group by p.id order by 6 $$;

create or replace function game.ready(s jsonb, g text, k int) returns jsonb language sql stable set search_path = '' as $$
 select jsonb_build_object('ver',3,'phase','ready','game',g,'title',r.title,'kind',case when q.prompt !~ '[A-Za-z]' then 'emoji' else 'text' end,'paced',r.paced,'typed',coalesce(q.typed, r.typed),'n',k,'secs',game.clock(q),
  'total',(select count(*) from game.questions x where x.game = g),
  'results',s->'results')
 from game.rounds r join game.questions q on q.game = r.game and q.n = k where r.game = g $$;

-- the winner of one game. The same person can win every game
create or replace function game.finish(s jsonb, g text) returns jsonb language sql stable set search_path = '' as $$
 select jsonb_build_object('ver',3,'phase','finish','game',g,'title',(select title from game.rounds where game = g),
  'results',(s->'results') || jsonb_build_object(g,jsonb_build_object('skipped','[]'::jsonb,'winners',
   (select coalesce(jsonb_agg(jsonb_build_object('place',k.pos,'id',k.id,'name',k.name) order by k.pos),'[]') from game.ranking(g) k where k.score > 0 and k.pos = 1)))) $$;

-- gifts still on the wheel: each gift can be won 2 times, then it comes off. A gift listed twice has two slices and twice the chance
create or replace function game.gifts_left(s jsonb) returns jsonb language sql stable set search_path = '' as $$
 select coalesce(jsonb_agg(x.p order by x.o),'[]') from (select e.p, e.o, count(*) over (partition by e.p) listed
  from game.settings, jsonb_array_elements_text(gifts) with ordinality e(p,o)) x
 where (select count(*) from jsonb_each(s->'results') r, jsonb_array_elements(r.value->'winners') w where w->>'prize' = x.p) < 2 * x.listed $$;

-- one wheel per game: only the winner spins
create or replace function game.next_place(s jsonb, g text) returns int language sql stable set search_path = '' as $$
 select (w->>'place')::int from jsonb_array_elements(s->'results'->g->'winners') w, game.rounds r
 where r.game = g and w->>'place' = '1' and not w ? 'prize' and jsonb_array_length(game.gifts_left(s)) > 0 $$;

-- the wheel screen for one game, before the spin
create or replace function game.open_wheel(s jsonb, g text) returns jsonb language sql stable set search_path = '' as $$
 select jsonb_build_object('ver',3,'phase','wheel','game',g,'title',title,'place',1,'prizes',game.gifts_left(s),'spin',null,'results',s->'results') from game.rounds
 where game = g and game.next_place(s, g) is not null $$;

-- spins for spoken questions that were opened but never spun are dropped
create or replace function game.tidy(res jsonb) returns jsonb language sql immutable set search_path = '' as $$
 select case when res ? 'wheel' then jsonb_set(res, '{wheel,winners}', (select coalesce(jsonb_agg(w order by (w->>'place')::int),'[]') from jsonb_array_elements(res->'wheel'->'winners') w where w ? 'prize')) else res end $$;

create or replace function game.set_winner(s jsonb, g text, pl int, patch jsonb) returns jsonb language sql immutable set search_path = '' as $$
 select jsonb_set(s, array['results',g,'winners'], (select coalesce(jsonb_agg(case when (w->>'place')::int = pl then w || patch else w end order by (w->>'place')::int),'[]')
  from jsonb_array_elements(s->'results'->g->'winners') w)) $$;

create or replace function game.do_spin(s jsonb) returns jsonb language plpgsql volatile set search_path = '' as $$
declare k int;
begin
 if s->>'phase' <> 'wheel' or s->'spin' <> 'null'::jsonb then return s; end if;
 k := floor(random() * jsonb_array_length(s->'prizes'))::int;
 return game.set_winner(s, s->>'game', (s->>'place')::int, jsonb_build_object('prize',s->'prizes'->k))
  || jsonb_build_object('spin',jsonb_build_object('k',k,'off',round(random()::numeric,3),'at',game.ms() + 700,'list',s->'prizes'));
end $$;

-- ---------- players ----------
create or replace function public.game_state() returns jsonb language sql volatile security definer set search_path = '' as
$$ select jsonb_build_object('v',v,'data',data,'now',game.ms()) from public.live_state where id = 1 $$;

create or replace function public.join_game(p_name text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare nm text := left(trim(regexp_replace(coalesce(p_name,''), '\s+', ' ', 'g')), 20); base text; i int := 1; r game.players; s jsonb;
begin
 if nm = '' then raise exception 'Please type your name.'; end if;
 if (select count(*) from game.players) >= 500 then raise exception 'The game is full.'; end if;
 base := nm;
 while exists (select 1 from game.players where lower(name) = lower(nm)) loop i := i + 1; nm := left(base,17) || ' ' || i; end loop;
 insert into game.players(name) values (nm) returning * into r;
 -- the host typed this name for the wheel before the person joined: give them the spin
 select data into s from public.live_state where id = 1;
 if s->>'phase' = 'wheel' and s->>'game' = 'wheel' and s->'spin' = 'null'::jsonb then
  select data into s from public.live_state where id = 1 for update;
  if s->>'phase' = 'wheel' and s->>'game' = 'wheel' and s->'spin' = 'null'::jsonb and exists (select 1 from jsonb_array_elements(s->'results'->'wheel'->'winners') w
    where w->>'place' = s->>'place' and w->>'id' is null and lower(w->>'name') = lower(r.name)) then
   update public.live_state set v = v + 1, data = game.set_winner(s, 'wheel', (s->>'place')::int, jsonb_build_object('id',r.id,'name',r.name)) where id = 1;
  end if;
 end if;
 return jsonb_build_object('token',r.token,'name',r.name);
end $$;

create or replace function public.send_answer(p_token uuid, p_choice int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb; pid uuid; q game.questions; t bigint := game.ms(); el int; full_ int;
begin
 select id into pid from game.players where token = p_token; if pid is null then raise exception 'Please join again.'; end if;
 select data into s from public.live_state where id = 1;
 if s->>'phase' <> 'open' or (s->>'typed')::boolean or t > (s->>'ends')::bigint + 700 then raise exception 'Time is up!'; end if;
 if t < (s->>'starts')::bigint - 300 then raise exception 'Wait for the question!'; end if;
 select * into q from game.questions where game = s->>'game' and n = (s->>'n')::int;
 if p_choice is null or p_choice < 0 or p_choice >= jsonb_array_length(q.choices) then raise exception 'Pick one of the answers.'; end if;
 full_ := (s->>'secs')::int * 1000; el := greatest(0, least(full_, t - (s->>'starts')::bigint));
 insert into game.answers(player, game, n, choice, points, ms) values (pid, q.game, q.n, p_choice, case when p_choice = q.correct then 1000 - (500 * el / full_) else 0 end, el) on conflict do nothing;
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.send_text(p_token uuid, p_text text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb; pid uuid; t bigint := game.ms(); x text := left(trim(regexp_replace(coalesce(p_text,''), '\s+', ' ', 'g')), 60);
begin
 select id into pid from game.players where token = p_token; if pid is null then raise exception 'Please join again.'; end if;
 select data into s from public.live_state where id = 1;
 if s->>'phase' <> 'open' or not coalesce((s->>'typed')::boolean, false) or t > (s->>'ends')::bigint + 700 then raise exception 'Time is up!'; end if;
 if t < (s->>'starts')::bigint - 300 then raise exception 'Wait for the question!'; end if;
 if x = '' then raise exception 'Type your answer first.'; end if;
 insert into game.answers(player, game, n, choice, points, ms, said) values (pid, s->>'game', (s->>'n')::int, -1, 0,
  greatest(0, least((s->>'secs')::int * 1000, t - (s->>'starts')::bigint)), x) on conflict do nothing;
 return jsonb_build_object('ok',true);
end $$;

-- each player gets only their own answers and positions
create or replace function public.my_status(p_token uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb; p game.players; a game.answers; g text; m_pos bigint; m_score bigint; m_of bigint; shown boolean; mine jsonb;
begin
 select * into p from game.players where token = p_token; if p.id is null then return null; end if;
 select data into s from public.live_state where id = 1; g := s->>'game';
 shown := s->>'phase' in ('reveal','finish','wheel');
 select * into a from game.answers where player = p.id and game = g and n = (s->>'n')::int;
 -- while a question is running, say nothing that gives away the answer
 if shown then select k.pos, k.score, (select count(*) from game.ranking(g)) into m_pos, m_score, m_of from game.ranking(g) k where k.id = p.id; end if;
 select coalesce(jsonb_agg(jsonb_build_object('game',r.game,'title',r.title,'pos',k.pos,'score',k.score,'of',(select count(*) from game.ranking(r.game)),
   'prize',(select w->'prize' from jsonb_array_elements(s->'results'->r.game->'winners') w where w->>'id' = p.id::text)) order by r.pos),'[]') into mine
  from game.rounds r cross join lateral game.ranking(r.game) k where k.id = p.id and s->'results' ? r.game;
 return jsonb_build_object('id',p.id,'name',p.name,'choice',a.choice,'said',a.said,'points',case when shown then a.points end,'ms',case when shown then a.ms end,
  'pos',m_pos,'score',m_score,'of',m_of,'games',mine,
  'spin',s->>'phase' = 'finish' and game.next_place(s, g) is not null and exists (select 1 from jsonb_array_elements(s->'results'->g->'winners') w where w->>'place' = '1' and w->>'id' = p.id::text),
  'extra',(select coalesce(jsonb_agg(w->'prize' order by (w->>'place')::int),'[]') from jsonb_array_elements(coalesce(s->'results'->'wheel'->'winners','[]')) w where w->>'id' = p.id::text and w ? 'prize'),
  'place',(select (w->>'place')::int from jsonb_array_elements(s->'results'->g->'winners') w where w->>'id' = p.id::text and s->>'phase' in ('finish','wheel')
    and jsonb_array_length(game.gifts_left(s)) > 0));
end $$;

create or replace function public.spin_wheel(p_token uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s jsonb; pid uuid;
begin
 select id into pid from game.players where token = p_token;
 select data into s from public.live_state where id = 1 for update;
 if s->>'phase' = 'finish' then s := coalesce(game.open_wheel(s, s->>'game'), s); end if; -- the winner can spin straight from the results
 if s->>'phase' <> 'wheel' or pid is null or not exists (select 1 from jsonb_array_elements(s->'results'->(s->>'game')->'winners') w
  where w->>'place' = s->>'place' and w->>'id' = pid::text) then raise exception 'It is not your turn to spin.'; end if;
 if s->'spin' = 'null'::jsonb then update public.live_state set data = game.do_spin(s), v = v + 1 where id = 1; end if;
end $$;

-- ---------- host ----------
create or replace function public.host_view(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb;
begin
 perform game.check_host(p_key); select data into s from public.live_state where id = 1;
 return jsonb_build_object('players',(select count(*) from game.players),'oral',true,'log',(select count(*) from game.winners),'gifts',(select gifts from game.settings),'left',game.gifts_left(s),
  'names',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name) order by joined desc),'[]') from game.players),
  'answered',(select count(*) from game.answers where game = s->>'game' and n = (s->>'n')::int),
  'games',(select jsonb_agg(jsonb_build_object('game',r.game,'title',r.title,'questions',(select count(*) from game.questions q where q.game = r.game),
    'prizes',jsonb_build_object('1',game.gifts_left(s)),'played',(select count(distinct player) from game.answers a where a.game = r.game)) order by r.pos) from game.rounds r where not r.hidden));
end $$;

create or replace function public.host_board(p_key text, p_game text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 return (select coalesce(jsonb_agg(jsonb_build_object('id',k.id,'name',k.name,'score',k.score,'correct',k.correct,'ms',k.ms,'pos',k.pos) order by k.pos),'[]') from game.ranking(p_game) k);
end $$;

-- what everyone typed for the question on screen, quickest first
create or replace function public.host_answers(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb;
begin
 perform game.check_host(p_key); select data into s from public.live_state where id = 1;
 return jsonb_build_object('answer',(select choices->>correct from game.questions where game = s->>'game' and n = (s->>'n')::int),
  'list',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'said',a.said,'ms',a.ms,'right',a.points > 0) order by a.ms),'[]')
   from game.answers a join game.players p on p.id = a.player where a.game = s->>'game' and a.n = (s->>'n')::int));
end $$;

-- the host picks who is right; everyone else is wrong. Points still depend on when each answer was sent
create or replace function public.host_mark(p_key text, p_v bigint, p_ids jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare s jsonb; cv bigint; q game.questions; full_ int;
begin
 perform game.check_host(p_key);
 select data, v into s, cv from public.live_state where id = 1 for update;
 if p_v is distinct from cv or s->>'phase' <> 'check' then return; end if;
 select * into q from game.questions where game = s->>'game' and n = (s->>'n')::int; full_ := (s->>'secs')::int * 1000;
 update game.answers a set points = case when p_ids ? a.player::text then 1000 - (500 * a.ms / full_) else 0 end, choice = case when p_ids ? a.player::text then q.correct else -1 end
  where a.game = q.game and a.n = q.n;
 update public.live_state set v = cv + 1, data = s || jsonb_build_object('phase','reveal','answer',q.choices->>q.correct,'note',q.note,
  'right',(select count(*) from game.answers where game = q.game and n = q.n and points > 0),'sent',(select count(*) from game.answers where game = q.game and n = q.n)) where id = 1;
end $$;

create or replace function public.host_act(p_key text, p_v bigint, p_act text, p_arg text default null) returns void language plpgsql security definer set search_path = '' as $$
declare s jsonb; cv bigint; o jsonb; q game.questions; g text; t bigint := game.ms(); ph text; pl int; sk jsonb; nx jsonb;
begin
 perform game.check_host(p_key);
 select data, v into s, cv from public.live_state where id = 1 for update;
 if p_v is distinct from cv then return; end if; -- a double press does nothing
 ph := s->>'phase'; g := coalesce(p_arg, s->>'game');
 if p_act = 'start' then
  if ph not in ('lobby','done') then raise exception 'Finish the game that is running first.'; end if;
  delete from game.answers where game = g;
  o := game.ready(s || jsonb_build_object('results',(s->'results') - g), g, 1);
  if o is null then raise exception 'This game has no questions yet.'; end if;
 elsif p_act = 'next' and ph = 'ready' then select * into q from game.questions where game = g and n = (s->>'n')::int;
  o := s || jsonb_build_object('phase','open','prompt',q.prompt,'image',q.image,'choices',case when (s->>'typed')::boolean then null else q.choices end,'starts',t + 3000,'ends',t + 3000 + (s->>'secs')::int * 1000); -- 3, 2, 1, so every phone shows it together
 elsif p_act = 'next' and ph = 'open' and (s->>'typed')::boolean then o := s || jsonb_build_object('phase','check');
 elsif p_act = 'recheck' and ph = 'reveal' and (s->>'typed')::boolean then o := (s || jsonb_build_object('phase','check')) - 'answer' - 'note' - 'right' - 'sent';
 elsif p_act = 'next' and ph = 'open' then select * into q from game.questions where game = g and n = (s->>'n')::int;
  o := s || jsonb_build_object('phase','reveal','correct',q.correct,'note',q.note,'counts',
   (select jsonb_agg((select count(*) from game.answers where game = q.game and n = q.n and choice = c) order by c) from generate_series(0, jsonb_array_length(q.choices)-1) c));
 elsif p_act = 'next' and ph = 'reveal' and (s->>'n')::int < (s->>'total')::int then o := game.ready(s, g, (s->>'n')::int + 1);
 elsif (p_act = 'next' and ph = 'reveal') or (p_act = 'end' and ph in ('ready','open','check','reveal')) then o := game.finish(s, g);
 elsif p_act = 'wheel' and (ph in ('lobby','finish','done') or (ph = 'wheel' and s->'spin' <> 'null'::jsonb)) then
  pl := game.next_place(s, g); if pl is null then raise exception 'There are no more wheels to spin for this game.'; end if;
  select jsonb_build_object('ver',3,'phase','wheel','game',g,'title',title,'place',pl,'prizes',game.gifts_left(s),'spin',null,'results',s->'results') into o from game.rounds where game = g;
 elsif p_act = 'spin' and ph in ('wheel','finish') then
  if ph = 'finish' then s := game.open_wheel(s, g); if s is null then raise exception 'There is no spin waiting for this game.'; end if; end if;
  o := game.do_spin(s);
 elsif p_act = 'oral' and (ph in ('lobby','done') or (ph = 'wheel' and s->'spin' <> 'null'::jsonb)) then
  -- a spin for a question asked out loud: p_arg is a player, or any name, or empty
  s := jsonb_set(s, '{results}', game.tidy(s->'results'));
  if jsonb_array_length(game.gifts_left(s)) = 0 then raise exception 'There are no gifts left on the wheel.'; end if;
  select coalesce(max((w->>'place')::int),0) + 1 into pl from jsonb_array_elements(coalesce(s->'results'->'wheel'->'winners','[]')) w;
  select jsonb_build_object('place',pl,'id',p.id,'name',p.name) into nx from game.players p where p.id::text = p_arg or lower(p.name) = lower(trim(p_arg)) limit 1;
  nx := coalesce(nx, jsonb_build_object('place',pl,'id',null,'name',coalesce(nullif(left(trim(p_arg),30),''),'Our winner')));
  o := jsonb_build_object('ver',3,'phase','wheel','game','wheel','title','Spin the wheel','place',pl,'prizes',game.gifts_left(s),'spin',null,
   'results',(s->'results') || jsonb_build_object('wheel',jsonb_build_object('skipped','[]'::jsonb,'winners',coalesce(s->'results'->'wheel'->'winners','[]') || jsonb_build_array(nx))));
 elsif p_act = 'skip' and g <> 'wheel' and (ph = 'finish' or (ph = 'wheel' and s->'spin' = 'null'::jsonb)) then
  if ph = 'finish' then s := game.open_wheel(s, g); if s is null then return; end if; end if;
  -- the winner has left: the best player who has no place yet takes over this one
  pl := (s->>'place')::int;
  select coalesce(jsonb_agg(w) filter (where (w->>'place')::int <> pl),'[]'), (s->'results'->g->'skipped') || coalesce(jsonb_agg(w->'id') filter (where (w->>'place')::int = pl),'[]')
   into nx, sk from jsonb_array_elements(s->'results'->g->'winners') w;
  select nx || jsonb_agg(z) into nx from (select jsonb_build_object('place',pl,'id',k.id,'name',k.name) z from game.ranking(g) k
   where k.score > 0 and not sk ? k.id::text and not exists (select 1 from jsonb_array_elements(nx) w where w->>'id' = k.id::text) order by k.pos limit 1) y having count(*) > 0;
  if nx is null then select coalesce(jsonb_agg(w),'[]') into nx from jsonb_array_elements(s->'results'->g->'winners') w where (w->>'place')::int <> pl; end if;
  s := jsonb_set(s, array['results',g], jsonb_build_object('skipped',sk,'winners',nx));
  if exists (select 1 from jsonb_array_elements(nx) w where (w->>'place')::int = pl) then o := s;
  else o := jsonb_build_object('ver',3,'phase','finish','game',g,'title',s->>'title','results',s->'results'); end if;
 elsif p_act = 'home' and ph in ('finish','wheel','done') then o := jsonb_build_object('ver',3,'phase','lobby','results',game.tidy(s->'results'));
 elsif p_act = 'done' and ph in ('lobby','finish') then o := jsonb_build_object('ver',3,'phase','done','results',s->'results');
 else return; end if;
 update public.live_state set data = o, v = cv + 1 where id = 1;
end $$;

create or replace function public.host_reset(p_key text, p_players boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key); delete from game.answers where true;
 if p_players then delete from game.players where true; end if;
 update public.live_state set v = v + 1, data = '{"ver":3,"phase":"lobby","results":{}}' where id = 1;
end $$;

create or replace function public.host_kick(p_key text, p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform game.check_host(p_key); delete from game.players where id = p_id; end $$;

create or replace function public.host_setup(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 return jsonb_build_object('gifts',(select gifts from game.settings),'rounds',(select jsonb_agg(jsonb_build_object('game',r.game,'title',r.title,'kind',r.kind,'paced',r.paced,'typed',r.typed,'prizes',r.prizes,
  'questions',(select coalesce(jsonb_agg(jsonb_build_object('prompt',prompt,'choices',choices,'correct',correct,'note',note,'secs',secs,'image',image,'typed',coalesce(q.typed, r.typed)) order by n),'[]') from game.questions q where q.game = r.game)) order by pos) from game.rounds r where not r.hidden));
end $$;

create or replace function public.host_save(p_key text, p_game text, p_items jsonb, p_prizes jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare q jsonb; i int := 0;
begin
 perform game.check_host(p_key);
 if (select data->>'phase' from public.live_state where id = 1) not in ('lobby','done') then raise exception 'Go back to the dashboard first. You can''t change things while a game is running.'; end if;
 if not exists (select 1 from game.rounds where game = p_game) then raise exception 'Unknown game.'; end if;
 if jsonb_array_length(p_items) not between 1 and 20 then raise exception 'Each game needs 1 to 20 questions.'; end if;
 if jsonb_typeof(p_prizes) <> 'object' or jsonb_array_length(p_prizes->'1') > 12 or jsonb_array_length(p_prizes->'2') > 12 or jsonb_array_length(p_prizes->'3') > 12 then raise exception 'A wheel can have at most 12 prizes.'; end if;
 delete from game.questions where game = p_game;
 for q in select * from jsonb_array_elements(p_items) loop i := i + 1;
  if trim(q->>'prompt') = '' or jsonb_array_length(q->'choices') not between 2 and 5 or (q->>'correct')::int not between 0 and jsonb_array_length(q->'choices') - 1
   then raise exception 'Question % needs a question, at least 2 answers and a right answer.', i; end if;
  if coalesce(q->>'image','') !~ '^(/img/[a-z0-9-]+\.(svg|png|jpg))?$' then raise exception 'Question % has a picture that can''t be used.', i; end if;
  insert into game.questions(game,n,prompt,choices,correct,note,secs,image,typed) values (p_game, i, q->>'prompt', q->'choices', (q->>'correct')::int, coalesce(q->>'note',''), least(60, greatest(5, (q->>'secs')::int)), coalesce(q->>'image',''), (q->>'typed')::boolean);
 end loop;
 update game.rounds set prizes = p_prizes where game = p_game;
end $$;

create or replace function public.host_winners(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 return (select coalesce(jsonb_agg(jsonb_build_object('id',id,'at',at,'title',title,'name',name,'prize',prize) order by id),'[]') from game.winners);
end $$;

create or replace function public.host_unlog(p_key text, p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin perform game.check_host(p_key); delete from game.winners where id = p_id; end $$;

create or replace function public.host_gifts(p_key text, p_gifts jsonb) returns void language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 if (select data->>'phase' from public.live_state where id = 1) = 'wheel' then raise exception 'Finish the spin first.'; end if;
 if jsonb_typeof(p_gifts) <> 'array' or jsonb_array_length(p_gifts) not between 1 and 16 then raise exception 'The wheel needs 1 to 16 gifts.'; end if;
 update game.settings set gifts = p_gifts where id = 1;
end $$;

create or replace function public.host_pace(p_key text, p_game text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin perform game.check_host(p_key); update game.rounds set paced = p_on where game = p_game; end $$;

create or replace function public.host_typed(p_key text, p_game text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 if (select data->>'phase' from public.live_state where id = 1) not in ('lobby','done') then raise exception 'Go back to the dashboard first.'; end if;
 update game.rounds set typed = p_on where game = p_game;
end $$;

revoke execute on all functions in schema game from public, anon, authenticated;
revoke execute on function public.game_state(), public.join_game(text), public.send_answer(uuid,int), public.my_status(uuid), public.spin_wheel(uuid), public.host_view(text), public.host_board(text,text),
 public.host_act(text,bigint,text,text), public.host_reset(text,boolean), public.host_kick(text,uuid), public.host_setup(text), public.host_save(text,text,jsonb,jsonb), public.host_pace(text,text,boolean), public.host_typed(text,text,boolean), public.host_gifts(text,jsonb), public.host_winners(text), public.host_unlog(text,bigint),
 public.send_text(uuid,text), public.host_answers(text), public.host_mark(text,bigint,jsonb) from public;
grant execute on function public.game_state(), public.join_game(text), public.send_answer(uuid,int), public.my_status(uuid), public.spin_wheel(uuid), public.host_view(text), public.host_board(text,text),
 public.host_act(text,bigint,text,text), public.host_reset(text,boolean), public.host_kick(text,uuid), public.host_setup(text), public.host_save(text,text,jsonb,jsonb), public.host_pace(text,text,boolean), public.host_typed(text,text,boolean), public.host_gifts(text,jsonb), public.host_winners(text), public.host_unlog(text,bigint),
 public.send_text(uuid,text), public.host_answers(text), public.host_mark(text,bigint,jsonb) to anon, authenticated;

select host_code as "YOUR HOST CODE" from game.settings;
