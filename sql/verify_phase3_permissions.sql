-- Connect as BH_STAFF_APP. Intentionally exercise privilege denials.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set serveroutput on size unlimited

declare
    visible_rows number;
    effective_privileges number;

    procedure denied(statement_text varchar2, test_name varchar2) is
        counted number;
    begin
        if statement_text like 'select %' then
            execute immediate statement_text into counted;
        else
            execute immediate statement_text;
        end if;
        raise_application_error(-20305, 'Unexpected access: ' || test_name);
    exception
        when others then
            if sqlcode not in (-942, -1031) then raise; end if;
            dbms_output.put_line('PASS DB ACCESS: ' || test_name || ' denied (' || sqlcode || ').');
    end;
begin
    if sys_context('USERENV','SESSION_USER') <> 'BH_STAFF_APP'
       or sys_context('USERENV','CON_NAME') <> 'FREEPDB1' then
        raise_application_error(-20305,'Connect as BH_STAFF_APP in FREEPDB1.');
    end if;
    select count(*) into effective_privileges from session_privs where privilege <> 'CREATE SESSION';
    if effective_privileges <> 0 then raise_application_error(-20305,'Unexpected system privileges.'); end if;
    select count(*) into visible_rows from best_holiday.bh_app_staff;
    if visible_rows < 4 then raise_application_error(-20305,'Fictional staff were not provisioned.'); end if;
    select count(*) into visible_rows from best_holiday.bh_departure_occupancy;
    if visible_rows < 2 then raise_application_error(-20305,'The original departure view is unavailable.'); end if;
    dbms_output.put_line('PASS DB ACCESS: runtime can read the staff and departure views; CREATE SESSION is its only system privilege.');
    select count(*) into visible_rows from best_holiday.bh_app_tours;
    if visible_rows < 1 then raise_application_error(-20305,'The tour view is unavailable.'); end if;
    select count(*) into visible_rows from best_holiday.bh_app_audit where rownum = 1;
    dbms_output.put_line('PASS DB ACCESS: runtime can read the granted tour and audit projections.');
    denied('select count(*) from best_holiday.audit_log', 'direct read on AUDIT_LOG');
    denied('select count(*) from best_holiday.insurance_family_member', 'direct read on INSURANCE_FAMILY_MEMBER');
    denied('select count(*) from best_holiday.staff', 'direct read on STAFF');
    denied('select count(*) from best_holiday.booking', 'direct read on BOOKING');
    denied('update best_holiday.booking set booking_status = ''PENDING'' where booking_id = -1', 'direct write on BOOKING');
end;
/
exit success rollback
