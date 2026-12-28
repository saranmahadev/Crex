-- Calls were removed from the app; this takes their objects away.

drop policy "hear own call topics" on realtime.messages;
drop trigger rooms_close_call on public.rooms;
drop function public.call_start, public.call_end, public.call_mode, public.call_join,
  public.call_leave, public.call_beat, public.call_speaker, public.call_moderate,
  public.call_state, public.call_signal, public.can_hear_topic;
drop function app.call_role, app.call_live, app.call_changed, app.call_on,
  app.call_leader, app.close_call;
drop table public.call_people, public.calls;
drop sequence public.call_sessions;
