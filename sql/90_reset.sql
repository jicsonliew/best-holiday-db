-- Destructive. Drops the coursework views, package and tables, leaving the owner account intact.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set verify off
set define on
set serveroutput on

-- A numeric input keeps the confirmation out of quoted SQL text.
accept bh_reset_code number default 0 prompt 'Permanently drop all Best Holiday data? Enter 202001 to proceed: '

declare
    marker_count pls_integer;
    package_count pls_integer;
    reset_order constant sys.odcivarchar2list := sys.odcivarchar2list(
        'REFUND', 'CANCELLATION', 'CANCELLATION_POLICY',
        'INVOICE', 'INSTALMENT_PLAN', 'PAYMENT',
        'INSURANCE_FAMILY_MEMBER', 'INSURANCE', 'BOOKING_PASSENGER',
        'BOOKING', 'FLIGHT', 'DEPARTURE', 'AGENT', 'CUSTOMER', 'ROOM_TYPE',
        'AUDIT_LOG', 'STAFF', 'STAFF_ROLE', 'DEPARTMENT', 'TOUR_PACKAGE'
    );
    remaining_tables pls_integer;
begin
    if sys_context('USERENV', 'SESSION_USER') <> 'BEST_HOLIDAY'
       or sys_context('USERENV', 'CURRENT_SCHEMA') <> 'BEST_HOLIDAY'
       or sys_context('USERENV', 'CON_NAME') <> 'FREEPDB1' then
        raise_application_error(-20004, 'Connect as BEST_HOLIDAY to FREEPDB1.');
    end if;

    if &bh_reset_code <> 202001 then
        raise_application_error(-20020, 'Reset cancelled. No tables were dropped.');
    end if;

    select count(*) into marker_count
      from user_tab_comments
     where table_name = 'TOUR_PACKAGE'
       and comments = 'WIA2001 Best Holiday disposable coursework schema';
    select count(*) into package_count from user_tables where table_name = 'TOUR_PACKAGE';
    select count(*) into remaining_tables from user_tables;

    if remaining_tables = 0 then
        dbms_output.put_line('Schema already has no tables.');
        return;
    end if;
    if package_count <> 1 or marker_count <> 1 then
        raise_application_error(-20021, 'The coursework schema marker is missing. No tables were dropped.');
    end if;

    for service in (select object_name from user_objects where object_type = 'PACKAGE'
                     and object_name in ('BH_OPERATIONS','BH_STAFF_MAINTENANCE')) loop
        execute immediate 'drop package ' || service.object_name;
        dbms_output.put_line('Dropped package ' || service.object_name);
    end loop;

    for report_view in (
        select view_name from user_views
         where view_name in ('BH_INVOICE_DETAILS','BH_BOOKING_BALANCES','BH_DEPARTURE_OCCUPANCY',
                             'BH_CANCELLATION_SUMMARY','BH_TRAVEL_READINESS',
                             'BH_APP_STAFF','BH_APP_ROOMS','BH_APP_LEADS','BH_APP_PASSENGERS',
                             'BH_APP_PAYMENTS','BH_APP_PLANS','BH_APP_FLIGHTS','BH_APP_TOURS','BH_APP_SCHEDULE','BH_APP_FAMILY','BH_APP_AUDIT',
                             'BH_APP_STAFF_DIRECTORY','BH_APP_DEPARTMENTS','BH_APP_ROLES','BH_APP_AGENTS')
         order by case when view_name = 'BH_INVOICE_DETAILS' then 0 else 1 end, view_name
    ) loop
        execute immediate 'drop view ' || report_view.view_name;
        dbms_output.put_line('Dropped view ' || report_view.view_name);
    end loop;

    for i in 1 .. reset_order.count loop
        begin
            execute immediate 'drop table ' || reset_order(i) || ' purge';
            dbms_output.put_line('Dropped ' || reset_order(i));
        exception
            when others then
                if sqlcode <> -942 then
                    raise;
                end if;
        end;
    end loop;
end;
/

undefine bh_reset_code
prompt BEST_HOLIDAY reset finished.
exit success rollback
