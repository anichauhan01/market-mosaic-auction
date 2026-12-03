-- Market Mosaic 2026, Round 2. Run once in Supabase > SQL Editor.
-- CHANGE THE TWO PASSWORDS BELOW BEFORE RUNNING.
create table settings(k text primary key, v text);
insert into settings values('pw_auctioneer','Tassavur_Auctioneer_1928'),('pw_finance','Tassavur_Finance_1947'),
 ('open','100'),('step','50'),('secs','75'),('angel','200'),('bailout','150'),('flash','100');
create table teams(id serial primary key, name text, wallet int default 1500, discount int default 0, card text, card_no int);
create table team_codes(team_id int primary key references teams, code text unique);
create table lots(seq int primary key, category text, asset text, winner int references teams, price int, status text default 'pending');
create table state(id int primary key default 1, seq int default 0, bid int default 0, leader int, ends_at timestamptz,
 is_open bool default false, collapse_after int default 18, collapse_done bool default false);
insert into state(id) values(1);
create table ledger(id serial primary key, ts timestamptz default now(), team_id int, kind text, amount int, balance_after int, note text);

alter table settings enable row level security; alter table team_codes enable row level security;
alter table teams enable row level security; alter table lots enable row level security;
alter table state enable row level security; alter table ledger enable row level security;
create policy r on teams for select using(true); create policy r on lots for select using(true);
create policy r on state for select using(true); create policy r on ledger for select using(true);
revoke all on settings, team_codes from anon, authenticated;
alter publication supabase_realtime add table teams, lots, state, ledger;

-- 10 teams with secret join codes (rename teams in Table Editor; read codes in team_codes)
do $$ declare i int; tid int; begin for i in 1..10 loop
 insert into teams(name) values('Team '||i) returning id into tid;
 insert into team_codes values(tid,'MM-'||upper(substr(md5(random()::text||i),1,4))); end loop; end $$;

-- 30 lots in your order: item, company, audience, repeated. Market Collapse runs after lot 18.
-- Reorder by editing the seq column in Table Editor.
do $$ declare
 p text[]:=array['Wireless Headphones','Sneakers','Sunscreen','Energy Bar','Sunglasses','Ready-to-Eat Meal','Smartwatch','Smart Water Bottle','Umbrella','Football'];
 b text[]:=array['Amul','Zomato','Nykaa','Lenskart','boAt','Decathlon','IKEA','Comet','Pepsi','ITC'];
 u text[]:=array['College Students','Young Working Professionals','Young Parents','Fitness Enthusiasts','Frequent Travellers','Senior Citizens','Gaming and Tech Enthusiasts','Modern Homemakers','Content Creators','Budget-Conscious Households'];
 i int; begin for i in 1..10 loop
 insert into lots(seq,category,asset) values((i-1)*3+1,'product',p[i]),((i-1)*3+2,'brand',b[i]),((i-1)*3+3,'audience',u[i]);
 end loop; end $$;

-- Internal helpers
create function chk(role text, pw text) returns void language plpgsql security definer set search_path=public as $$
begin if not exists(select 1 from settings where k='pw_'||role and v=pw) then raise exception 'Wrong password'; end if; end $$;

create function adj(tid int, x int, note text, kind text default 'collapse') returns void language plpgsql security definer set search_path=public as $$
declare o int; n int; begin select wallet into o from teams where id=tid; n:=greatest(o+x,0);
 update teams set wallet=n where id=tid;
 insert into ledger(team_id,kind,amount,balance_after,note) values(tid,kind,n-o,n,note); end $$;

create function do_bid(tid int, amt int) returns void language plpgsql security definer set search_path=public as $$
declare s state%rowtype; l lots%rowtype; w int; need int;
begin
 select * into s from state where id=1 for update;
 if not s.is_open or now()>s.ends_at then raise exception 'Bidding is closed'; end if;
 select * into l from lots where seq=s.seq; select wallet into w from teams where id=tid;
 need:=case when s.leader is null then (select v::int from settings where k='open') else s.bid+(select v::int from settings where k='step') end;
 if amt<>need then raise exception 'Next valid bid is %',need; end if;
 if amt>w then raise exception 'Not enough Mosaic Points'; end if;
 if exists(select 1 from lots where winner=tid and category=l.category) then raise exception 'You already own a %',l.category; end if;
 update state set bid=amt, leader=tid, ends_at=greatest(ends_at, now()+interval '10 seconds') where id=1;
end $$;
revoke execute on function chk, adj, do_bid from public, anon, authenticated;

-- Public functions
create function check_staff(r text, p text) returns boolean language sql security definer set search_path=public as
 $$ select exists(select 1 from settings where k='pw_'||r and v=p) $$;
create function team_login(c text) returns table(id int, name text) language sql security definer set search_path=public as
 $$ select t.id,t.name from teams t join team_codes k on k.team_id=t.id where k.code=upper(trim(c)) $$;
create function place_bid(c text, amt int) returns void language plpgsql security definer set search_path=public as $$
declare tid int; begin select team_id into tid from team_codes where code=upper(trim(c));
 if tid is null then raise exception 'Unknown team code'; end if; perform do_bid(tid,amt); end $$;
create function bid_for(pw text, tid int, amt int) returns void language plpgsql security definer set search_path=public as $$
begin perform chk('auctioneer',pw); perform do_bid(tid,amt); end $$;

create function open_next(pw text) returns void language plpgsql security definer set search_path=public as $$
declare s state%rowtype; n int; begin perform chk('auctioneer',pw);
 select * into s from state where id=1 for update;
 if s.is_open then raise exception 'Close the current lot first'; end if;
 select min(seq) into n from lots where status='pending';
 if n is null then raise exception 'All lots are sold'; end if;
 if n>s.collapse_after and not s.collapse_done then raise exception 'Run the Market Collapse first'; end if;
 update lots set status='live' where seq=n;
 update state set seq=n,bid=0,leader=null,is_open=true,ends_at=now()+((select v::int from settings where k='secs')||' seconds')::interval where id=1;
end $$;

create function close_lot(pw text) returns void language plpgsql security definer set search_path=public as $$
declare s state%rowtype; l lots%rowtype; d int; p int; begin perform chk('auctioneer',pw);
 select * into s from state where id=1 for update;
 if not s.is_open then raise exception 'No lot is open'; end if;
 select * into l from lots where seq=s.seq;
 if s.leader is null then update lots set status='pending' where seq=s.seq;
 else select discount into d from teams where id=s.leader; p:=greatest(s.bid-d,0);
  perform adj(s.leader,-p,'Won '||l.asset||' ('||l.category||')','purchase');
  update teams set discount=0 where id=s.leader;
  update lots set winner=s.leader,price=p,status='sold' where seq=s.seq; end if;
 update state set is_open=false where id=1;
end $$;

create function market_collapse(pw text) returns void language plpgsql security definer set search_path=public as $$
declare names text[]:=array['The Wealth Swap','The Tax Collector','The Angel Investor','The Flash Sale','Bankruptcy','Supply Chain Disruption','Jackpot','The Bailout Deal','Inflation Shock','Government Subsidy'];
 r record; top int; topw int; sw int; d int; i int:=0;
begin perform chk('auctioneer',pw);
 if (select collapse_done or is_open from state where id=1) then raise exception 'Not available now'; end if;
 select id,wallet into top,topw from teams order by wallet desc,id limit 1;
 create temp table snap on commit drop as select id,wallet from teams;
 for r in select id from teams order by random() loop
  i:=i+1; select wallet into sw from snap where id=r.id;
  update teams set card=names[i],card_no=i where id=r.id;
  d:=case i when 1 then topw-sw when 2 then -round(sw*.2)::int when 3 then (select v::int from settings where k='angel')
   when 5 then -round(sw*.25)::int when 6 then -round(sw*.2)::int when 7 then round(sw*.3)::int
   when 8 then (select v::int from settings where k='bailout') when 9 then -round(sw*.15)::int
   when 10 then round(sw*.2)::int else 0 end;
  if r.id=top and i in(1,2) then d:=0; elsif i in(1,2) then perform adj(top,-d,'From '||names[i]); end if;
  if i=4 then update teams set discount=(select v::int from settings where k='flash') where id=r.id; end if;
  perform adj(r.id,d,names[i]);
 end loop;
 update state set collapse_done=true where id=1;
end $$;

create function reset_all(pw text) returns void language plpgsql security definer set search_path=public as $$
begin perform chk('auctioneer',pw);
 update teams set wallet=1500,discount=0,card=null,card_no=null where true;
 update lots set winner=null,price=null,status='pending' where true;
 update state set seq=0,bid=0,leader=null,ends_at=null,is_open=false,collapse_done=false where id=1;
 delete from ledger where true; end $$;
