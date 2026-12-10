-- Started by tests/run_concurrency.py after the holder reaches its prompt.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define on
set verify off
set echo off
set autocommit off
set serveroutput on

@@require_owner.sql

prompt WAITER STARTED

declare
    test_name varchar2(12) := '&1';
    row_key number;
    available number;
    operation_date date;
begin
    dbms_application_info.set_module('BH_PHASE2_LOCK_TEST',test_name || '-WAITER');
    select departure_date - 1 into operation_date from departure where departure_id = 1;

    if test_name = 'CAPACITY' then
        bh_operations.create_booking(1,2,1,operation_date,sys.odcinumberlist(2),sys.odcinumberlist(1),row_key);
        select remaining_seats into available from bh_departure_occupancy where departure_id = 1;
        if available <> 13 then raise_application_error(-20292,'The waiter did not reserve exactly one seat.'); end if;
    elsif test_name = 'PAYMENT' then
        bh_operations.record_payment(3,101,operation_date,'BALANCE',2100,'CASH','P2-LOCK-WAITER',row_key);
        select outstanding_balance into available from bh_booking_balances where booking_id = 101;
        if available <> 0 then raise_application_error(-20292,'The waiter did not pay the remaining 2100.'); end if;
    else
        raise_application_error(-20292,'Use CAPACITY or PAYMENT for the lock test.');
    end if;
    dbms_output.put_line('WAITER ' || test_name || ' rechecked the limit and succeeded after rollback.');
end;
/

rollback;
prompt WAITER ROLLED BACK
exit success rollback
