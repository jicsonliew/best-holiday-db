-- Reapply the runtime object grants after a coursework schema rebuild.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
@@require_owner.sql
@@phase3_runtime_grants.sql
prompt BH_STAFF_APP runtime object grants refreshed.
exit success rollback
