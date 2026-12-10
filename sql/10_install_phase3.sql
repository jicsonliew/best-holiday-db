whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
@@require_owner.sql
@@V006__staff_app_views.sql
@@V007__staff_workflows.sql
@@verify_staff_workflow_install.sql

declare
    valid_views pls_integer;
begin
    select count(*) into valid_views from user_objects
     where object_type = 'VIEW' and status = 'VALID'
       and object_name in ('BH_APP_STAFF','BH_APP_ROOMS','BH_APP_LEADS','BH_APP_PASSENGERS',
                           'BH_APP_PAYMENTS','BH_APP_PLANS','BH_APP_FLIGHTS');
    if valid_views <> 7 then raise_application_error(-20300, 'Staff app view installation is incomplete.'); end if;
end;
/

prompt BEST_HOLIDAY Phase 3 read views installed.
exit success rollback
