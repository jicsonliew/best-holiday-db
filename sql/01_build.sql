whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set define off

@@require_owner.sql

declare
    existing_objects pls_integer;
begin
    select count(*) into existing_objects from user_objects;
    if existing_objects <> 0 then
        raise_application_error(-20002, 'Build requires an empty BEST_HOLIDAY schema.');
    end if;
end;
/

@@V001__create_tables.sql
@@V002__add_relationships.sql
@@V003__protect_issued_invoices_and_audit.sql

declare
    tables_found pls_integer;
    fks_found    pls_integer;
    triggers_ok  pls_integer;
begin
    select count(*) into tables_found from user_tables;
    select count(*) into fks_found from user_constraints where constraint_type = 'R';
    select count(*) into triggers_ok
      from user_triggers t join user_objects o
        on o.object_name = t.trigger_name and o.object_type = 'TRIGGER'
     where t.trigger_name in ('TRG_INVOICE_FREEZE_TOTAL', 'TRG_AUDIT_APPEND_ONLY')
       and t.status = 'ENABLED' and o.status = 'VALID';

    if tables_found <> 20 or fks_found <> 22 or triggers_ok <> 2 then
        raise_application_error(-20003, 'Build is incomplete. Check SQL*Plus output and trigger errors.');
    end if;
end;
/

prompt BEST_HOLIDAY build applied 3 migrations.
exit success rollback
