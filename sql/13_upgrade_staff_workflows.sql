-- Owner-only upgrade for an installed Phase 3 database.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
@@require_owner.sql
@@V004__business_operations.sql
@@V007__staff_workflows.sql
@@verify_staff_workflow_install.sql
@@staff_workflow_grants.sql
prompt Best Holiday staff workflows upgraded.
exit success rollback
