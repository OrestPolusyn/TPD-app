-- The chat watch moves out of Claude's weekday peak hours (about 14:00–20:00
-- Madrid), when the scheduled Claude pass that follows each read at :05 uses
-- up the owner's limit fastest: it now reads the groups at 07:00, 10:00,
-- 13:00 and 21:00 Madrid time. The channel statistics snapshot moves with it
-- to 13:00 and 21:00. As in 0038, pg_cron runs in UTC and Madrid switches
-- between UTC+2 and UTC+1, so the job fires at both candidate hours and only
-- the one that is a watch hour in Madrid goes through.
create or replace function chatwatch_scheduled_run()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hour   int := extract(hour from now() at time zone 'Europe/Madrid');
  v_url    text;
  v_secret text;
begin
  if v_hour not in (7, 10, 13, 21) then
    return;
  end if;
  perform chatwatch_trigger_run();

  if v_hour not in (13, 21) then
    return;
  end if;
  select value into v_url from app_settings where key = 'site_url';
  select value into v_secret from app_settings where key = 'dispatch_secret';
  if v_url is null or v_secret is null then
    return;
  end if;
  perform net.http_post(
    url     := rtrim(v_url, '/') || '/api/stats/snapshot',
    body    := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-dispatch-secret', v_secret),
    timeout_milliseconds := 30000
  );
end;
$$;

revoke all on function chatwatch_scheduled_run() from public, anon, authenticated;

select cron.unschedule('chatwatch-madrid');
select cron.schedule('chatwatch-madrid', '0 5,6,8,9,11,12,19,20 * * *', 'select public.chatwatch_scheduled_run()');
