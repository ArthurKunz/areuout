-- Der KI-Import ist pausiert (Arthur 2026-12-17): oeffentliche Partys kommen von Hand.
-- Code, Edge Function party-agent und Jobs bleiben. Wieder einschalten: active := true.
select cron.alter_job(jobid, active := false)
from cron.job
where jobname in ('party-agent-club', 'party-agent-concert', 'party-agent-festival',
                  'party-agent-open-air', 'party-agent-finish', 'agent-expire-candidates');
