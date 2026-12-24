-- Christmas games: paste all of this into Supabase > SQL Editor > New query, then press Run.
-- The last line prints your HOST CODE. It is safe to run again: nothing is deleted.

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
insert into game.rounds values ('quiz',1,'Christmas story quiz','text'),('emojis',2,'Guess the emojis','emoji'),('carols',3,'Complete the carol','text') on conflict do nothing;
insert into public.live_state values (1, 1, jsonb_build_object('phase','lobby','winners','[]'::jsonb,'prizes',
 '["€10 cash","€10 Amazon gift card","€5 coffee voucher","Box of chocolates","€10 book voucher","Pick the closing song","€10 phone top-up","Christmas mug","€10 supermarket voucher","Devotional e-book","Prayer call with Pastor","Winner''s choice"]'::jsonb)) on conflict do nothing;
insert into game.questions select * from (values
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

create or replace function game.ms() returns bigint language sql volatile set search_path = '' as
$$ select floor(extract(epoch from clock_timestamp()) * 1000)::bigint $$;

create or replace function game.check_host(p_key text) returns void language plpgsql set search_path = '' as $$
begin if not exists (select 1 from game.settings where host_code = upper(trim(p_key))) then raise exception 'That host code is not right.'; end if; end $$;

create or replace function game.ready(s jsonb, g text, k int) returns jsonb language sql stable set search_path = '' as $$
 select jsonb_build_object('phase','ready','game',g,'title',r.title,'kind',r.kind,'n',k,'secs',q.secs,
  'total',(select count(*) from game.questions x where x.game = g),
  'prompt',case when r.kind = 'emoji' then null else q.prompt end,'winners',s->'winners','prizes',s->'prizes')
 from game.rounds r join game.questions q on q.game = r.game and q.n = k where r.game = g $$;

create or replace function game.board(s jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare top jsonb; w record; ws jsonb := s->'winners';
begin
 select coalesce(jsonb_agg(jsonb_build_object('name',name,'score',score) order by score desc, t), '[]') into top from
  (select p.name, sum(a.points) score, sum(a.ms) t from game.answers a join game.players p on p.id = a.player
   where a.game = s->>'game' group by p.id having sum(a.points) > 0 order by 2 desc, 3 limit 5) z;
 -- one prize each: the best scorer who has not won yet
 select p.id, p.name into w from game.answers a join game.players p on p.id = a.player
  where a.game = s->>'game' and not exists (select 1 from jsonb_array_elements(ws) e where e->>'id' = p.id::text)
  group by p.id having sum(a.points) > 0 order by sum(a.points) desc, sum(a.ms) limit 1;
 if found then ws := ws || jsonb_build_array(jsonb_build_object('id',w.id,'name',w.name,'title',s->>'title')); end if;
 return jsonb_build_object('phase','board','game',s->>'game','title',s->>'title','top',top,'winner',w.name,'winners',ws,'prizes',s->'prizes');
end $$;

create or replace function game.do_spin(s jsonb) returns jsonb language plpgsql volatile set search_path = '' as $$
declare t int := (s->>'turn')::int; left_ jsonb; k int; ws jsonb := s->'winners';
begin
 if s->>'phase' <> 'wheel' or s->'spin' <> 'null'::jsonb then return s; end if;
 select jsonb_agg(jsonb_build_object('i',o-1,'p',p) order by o) into left_ from jsonb_array_elements_text(s->'prizes') with ordinality e(p,o)
  where not exists (select 1 from jsonb_array_elements(ws) w where (w->>'pi')::int = o-1);
 if left_ is null then raise exception 'There are no prizes left on the wheel.'; end if;
 k := floor(random() * jsonb_array_length(left_))::int;
 ws := jsonb_set(ws, array[t::text], (ws->t) || jsonb_build_object('pi',left_->k->'i','prize',left_->k->'p'));
 return s || jsonb_build_object('winners',ws,'spin',jsonb_build_object('k',k,'off',round(random()::numeric,3),'at',game.ms(),
  'list',(select jsonb_agg(x->'p' order by o) from jsonb_array_elements(left_) with ordinality y(x,o))));
end $$;

-- ---------- players ----------
create or replace function public.game_state() returns jsonb language sql volatile security definer set search_path = '' as
$$ select jsonb_build_object('v',v,'data',data,'now',game.ms()) from public.live_state where id = 1 $$;

create or replace function public.join_game(p_name text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare nm text := left(trim(regexp_replace(coalesce(p_name,''), '\s+', ' ', 'g')), 20); base text; i int := 1; r game.players;
begin
 if nm = '' then raise exception 'Please type your name.'; end if;
 if (select count(*) from game.players) >= 500 then raise exception 'The game is full.'; end if;
 base := nm;
 while exists (select 1 from game.players where lower(name) = lower(nm)) loop i := i + 1; nm := left(base,17) || ' ' || i; end loop;
 insert into game.players(name) values (nm) returning * into r;
 return jsonb_build_object('token',r.token,'name',r.name);
end $$;

create or replace function public.send_answer(p_token uuid, p_choice int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb; pid uuid; q game.questions; t bigint := game.ms(); el int;
begin
 select id into pid from game.players where token = p_token; if pid is null then raise exception 'Please join again.'; end if;
 select data into s from public.live_state where id = 1;
 if s->>'phase' <> 'open' or t > (s->>'ends')::bigint + 700 then raise exception 'Time is up!'; end if;
 select * into q from game.questions where game = s->>'game' and n = (s->>'n')::int;
 if p_choice is null or p_choice < 0 or p_choice >= jsonb_array_length(q.choices) then raise exception 'Pick one of the answers.'; end if;
 el := greatest(0, least(q.secs * 1000, t - (s->>'starts')::bigint));
 insert into game.answers values (pid, q.game, q.n, p_choice, case when p_choice = q.correct then 1000 - (500 * el / (q.secs * 1000)) else 0 end, el) on conflict do nothing;
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.my_status(p_token uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb; p game.players; a game.answers; sc int; rk int; shown boolean;
begin
 select * into p from game.players where token = p_token; if p.id is null then return null; end if;
 select data into s from public.live_state where id = 1;
 shown := s->>'phase' in ('reveal','board');
 select * into a from game.answers where player = p.id and game = s->>'game' and n = (s->>'n')::int;
 -- points for a question still running stay hidden
 select coalesce(sum(points),0) into sc from game.answers where player = p.id and game = s->>'game' and (shown or n is distinct from (s->>'n')::int);
 if shown then select 1 + count(*) into rk from (select sum(points) x from game.answers where game = s->>'game' group by player) z where x > sc; end if;
 return jsonb_build_object('id',p.id,'name',p.name,'choice',a.choice,'points',case when shown then a.points end,'score',sc,'rank',rk,
  'turn',coalesce(s->>'phase' = 'wheel' and s->'winners'->(s->>'turn')::int->>'id' = p.id::text, false));
end $$;

create or replace function public.spin_wheel(p_token uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s jsonb; pid uuid;
begin
 select id into pid from game.players where token = p_token;
 select data into s from public.live_state where id = 1 for update;
 if s->>'phase' <> 'wheel' or pid is null or s->'winners'->(s->>'turn')::int->>'id' is distinct from pid::text then raise exception 'It is not your turn to spin.'; end if;
 if s->'spin' = 'null'::jsonb then update public.live_state set data = game.do_spin(s), v = v + 1 where id = 1; end if;
end $$;

-- ---------- host ----------
create or replace function public.host_view(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jsonb;
begin
 perform game.check_host(p_key); select data into s from public.live_state where id = 1;
 return jsonb_build_object('players',(select count(*) from game.players),
  'names',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name) order by joined desc),'[]') from (select * from game.players order by joined desc limit 80) x),
  'answered',(select count(*) from game.answers where game = s->>'game' and n = (s->>'n')::int));
end $$;

create or replace function public.host_next(p_key text, p_v bigint, p_to text default null) returns void language plpgsql security definer set search_path = '' as $$
declare s jsonb; cv bigint; o jsonb; q game.questions; g text; t bigint := game.ms(); k int;
begin
 perform game.check_host(p_key);
 select data, v into s, cv from public.live_state where id = 1 for update;
 if p_v <> cv then return; end if; -- a double press does nothing
 if p_to = 'board' and s->>'phase' in ('ready','open','reveal') then o := game.board(s);
 elsif p_to = 'spin' then o := game.do_spin(s);
 else case s->>'phase'
  when 'lobby' then select game into g from game.rounds order by pos limit 1; o := game.ready(s, g, 1);
  when 'ready' then select * into q from game.questions where game = s->>'game' and n = (s->>'n')::int;
   o := s || jsonb_build_object('phase','open','prompt',q.prompt,'choices',q.choices,'starts',t,'ends',t + q.secs * 1000);
  when 'open' then select * into q from game.questions where game = s->>'game' and n = (s->>'n')::int;
   o := s || jsonb_build_object('phase','reveal','correct',q.correct,'note',q.note,'counts',
    (select jsonb_agg((select count(*) from game.answers where game = q.game and n = q.n and choice = c) order by c) from generate_series(0, jsonb_array_length(q.choices)-1) c));
  when 'reveal' then if (s->>'n')::int < (s->>'total')::int then o := game.ready(s, s->>'game', (s->>'n')::int + 1); else o := game.board(s); end if;
  when 'board' then select r.game into g from game.rounds r where r.pos > (select pos from game.rounds where game = s->>'game') order by pos limit 1;
   if g is not null then o := game.ready(s, g, 1);
   else o := jsonb_build_object('phase',case when jsonb_array_length(s->'winners') > 0 then 'wheel' else 'done' end,'turn',0,'spin',null,'winners',s->'winners','prizes',s->'prizes'); end if;
  when 'wheel' then k := (s->>'turn')::int + 1;
   o := s || case when k < jsonb_array_length(s->'winners') then jsonb_build_object('turn',k,'spin',null) else jsonb_build_object('phase','done') end;
  else return; end case;
 end if;
 update public.live_state set data = o, v = cv + 1 where id = 1;
end $$;

create or replace function public.host_reset(p_key text, p_players boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key); delete from game.answers where true;
 if p_players then delete from game.players where true; end if;
 update public.live_state set v = v + 1, data = jsonb_build_object('phase','lobby','winners','[]'::jsonb,'prizes',data->'prizes') where id = 1;
end $$;

create or replace function public.host_kick(p_key text, p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
begin perform game.check_host(p_key); delete from game.players where id = p_id; end $$;

create or replace function public.host_setup(p_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
 perform game.check_host(p_key);
 return jsonb_build_object('prizes',(select data->'prizes' from public.live_state where id = 1),'rounds',(select jsonb_agg(jsonb_build_object('game',r.game,'title',r.title,'kind',r.kind,
  'questions',(select jsonb_agg(jsonb_build_object('prompt',prompt,'choices',choices,'correct',correct,'note',note,'secs',secs) order by n) from game.questions q where q.game = r.game)) order by pos) from game.rounds r));
end $$;

create or replace function public.host_save(p_key text, p_game text, p_items jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare q jsonb; i int := 0;
begin
 perform game.check_host(p_key);
 if (select data->>'phase' from public.live_state where id = 1) not in ('lobby','done') then raise exception 'You can only change this before the game starts.'; end if;
 if p_game = 'prizes' then
  if jsonb_array_length(p_items) not between 3 and 16 then raise exception 'The wheel needs 3 to 16 prizes.'; end if;
  update public.live_state set data = data || jsonb_build_object('prizes',p_items), v = v + 1 where id = 1; return; end if;
 if not exists (select 1 from game.rounds where game = p_game) then raise exception 'Unknown game.'; end if;
 if jsonb_array_length(p_items) not between 1 and 20 then raise exception 'Each game needs 1 to 20 questions.'; end if;
 delete from game.questions where game = p_game;
 for q in select * from jsonb_array_elements(p_items) loop i := i + 1;
  if trim(q->>'prompt') = '' or jsonb_array_length(q->'choices') not between 2 and 4 or (q->>'correct')::int not between 0 and jsonb_array_length(q->'choices') - 1
   then raise exception 'Question % needs a question, at least 2 answers and a right answer.', i; end if;
  insert into game.questions values (p_game, i, q->>'prompt', q->'choices', (q->>'correct')::int, coalesce(q->>'note',''), least(60, greatest(5, (q->>'secs')::int)));
 end loop;
end $$;

revoke execute on all functions in schema game from public, anon, authenticated;
revoke execute on function public.game_state(), public.join_game(text), public.send_answer(uuid,int), public.my_status(uuid), public.spin_wheel(uuid), public.host_view(text),
 public.host_next(text,bigint,text), public.host_reset(text,boolean), public.host_kick(text,uuid), public.host_setup(text), public.host_save(text,text,jsonb) from public;
grant execute on function public.game_state(), public.join_game(text), public.send_answer(uuid,int), public.my_status(uuid), public.spin_wheel(uuid), public.host_view(text),
 public.host_next(text,bigint,text), public.host_reset(text,boolean), public.host_kick(text,uuid), public.host_setup(text), public.host_save(text,text,jsonb) to anon, authenticated;

select host_code as "YOUR HOST CODE" from game.settings;
