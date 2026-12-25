-- One rule more: the room's sounds come from the auctioneer's phone only.
-- It can be changed at any time, like other rules that decide no bid.
do $$
declare
  old text := pg_get_functiondef('app.default_rules()'::regprocedure);
  save text := pg_get_functiondef('public.save_rules(uuid, jsonb)'::regprocedure);
begin
  if position($a$'alert', true,$a$ in old) = 0 or position($a$'alert', 'auto_next',$a$ in save) = 0 then
    raise exception 'the functions are not as expected';
  end if;
  execute replace(old, $a$'alert', true,$a$, $a$'alert', true, 'speaker_only', false,$a$);
  execute replace(save, $a$'alert', 'auto_next',$a$, $a$'alert', 'speaker_only', 'auto_next',$a$);
end $$;
