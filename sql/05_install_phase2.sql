whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off

@@require_owner.sql
@@V004__business_operations.sql
@@V005__business_reports.sql

show errors package bh_operations
show errors package body bh_operations

declare
    valid_units pls_integer;
    valid_views pls_integer;
begin
    select count(*) into valid_units
      from user_objects
     where object_name = 'BH_OPERATIONS'
       and object_type in ('PACKAGE', 'PACKAGE BODY') and status = 'VALID';
    if valid_units <> 2 then
        raise_application_error(-20100, 'BH_OPERATIONS did not compile.');
    end if;
    select count(*) into valid_views from user_objects
     where object_name in ('BH_DEPARTURE_OCCUPANCY','BH_BOOKING_BALANCES','BH_CANCELLATION_SUMMARY',
                           'BH_INVOICE_DETAILS','BH_TRAVEL_READINESS')
       and object_type = 'VIEW' and status = 'VALID';
    if valid_views <> 5 then
        raise_application_error(-20100, 'The Phase 2 report views are incomplete.');
    end if;
end;
/

prompt BEST_HOLIDAY Phase 2 operations and report views installed.
exit success rollback
