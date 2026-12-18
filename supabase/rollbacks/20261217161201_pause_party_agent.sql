-- Rollback zu supabase/migrations/20261217161201_pause_party_agent.sql: der KI-Import laeuft wieder.
select cron.alter_job(jobid, active := true)
from cron.job
where jobname in ('party-agent-club', 'party-agent-concert', 'party-agent-festival',
                  'party-agent-open-air', 'party-agent-finish', 'agent-expire-candidates');
