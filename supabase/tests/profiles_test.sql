create function pg_temp.denied(q text, label text) returns void language plpgsql as $$
begin
  begin
    execute q;
  exception when insufficient_privilege then return;
  end;
  raise exception '% : allowed: %', label, q;
end $$;
create function pg_temp.ok(cond boolean, label text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception '% failed', label; end if;
end $$;

insert into auth.users values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com', '{"full_name":"  Asha  "}'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com', '{}');

-- ACCESS-1
select pg_temp.ok((select count(*) = 2 from public.profiles), 'ACCESS-1 count');
select pg_temp.ok((select full_name = 'Asha' and email = 'a@example.com' and created_at is not null
  from public.profiles where id::text like '%a'), 'ACCESS-1 fields');
select pg_temp.ok((select full_name = 'Player' from public.profiles where id::text like '%b'), 'ACCESS-1 fallback');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
-- ACCESS-2
select pg_temp.ok((select count(*) = 1 and min(email) = 'a@example.com' from public.profiles), 'ACCESS-2');
-- ACCESS-3
update public.profiles set full_name = 'Asha R', avatar_url = 'x.png';
select pg_temp.ok((select full_name = 'Asha R' and avatar_url = 'x.png' from public.profiles), 'ACCESS-3 update');
do $$ begin
  update public.profiles set full_name = '   ';
  raise exception 'ACCESS-3 blank name accepted';
exception when check_violation then null;
end $$;
-- ACCESS-4
update public.profiles set full_name = 'Hacked' where id::text like '%b';
select pg_temp.denied($q$update public.profiles set email = 'z@example.com'$q$, 'ACCESS-4');
select pg_temp.denied($q$update public.profiles set id = gen_random_uuid()$q$, 'ACCESS-4');
select pg_temp.denied($q$update public.profiles set created_at = now()$q$, 'ACCESS-4');
-- ACCESS-6
select pg_temp.denied($q$insert into public.profiles (id, email, full_name) values (gen_random_uuid(), 'x@x.com', 'x')$q$, 'ACCESS-6');
select pg_temp.denied('delete from public.profiles', 'ACCESS-6');
select pg_temp.denied('truncate public.profiles', 'ACCESS-6');

reset role;
select pg_temp.ok((select full_name = 'Player' from public.profiles where id::text like '%b'), 'ACCESS-4 other row');

set role anon;
reset request.jwt.claim.sub;
-- ACCESS-5
select pg_temp.denied('select * from public.profiles', 'ACCESS-5');
select pg_temp.denied($q$update public.profiles set full_name = 'x'$q$, 'ACCESS-5');
reset role;

delete from auth.users;
select pg_temp.ok((select count(*) = 0 from public.profiles), 'ACCESS-1 removed with account');
