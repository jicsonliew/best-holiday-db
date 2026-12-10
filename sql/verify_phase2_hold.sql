-- Started by tests/run_concurrency.py with CAPACITY or PAYMENT as argument 1.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define on
set verify off
set echo off
set autocommit off
set serveroutput on

@@require_owner.sql

declare
    test_name varchar2(12) := '&1';
    p_key number;
    row_key number;
    available number;
    operation_date date;
    passengers sys.odcinumberlist := sys.odcinumberlist();
    rooms sys.odcinumberlist := sys.odcinumberlist();
begin
    dbms_application_info.set_module('BH_PHASE2_LOCK_TEST',test_name || '-HOLDER');
    select departure_date - 1 into operation_date from departure where departure_id = 1;

    if test_name = 'CAPACITY' then
        select remaining_seats into available from bh_departure_occupancy where departure_id = 1;
        if available <> 14 then raise_application_error(-20292,'Run on the original seed with 14 open seats.'); end if;
        for i in 1 .. available loop
            bh_operations.find_or_register_customer(
                1,'Fictional lock test passenger','P2-LOCK-' || to_char(i,'TM9'),date '2036-01-01',p_key);
            passengers.extend;
            rooms.extend;
            passengers(i) := p_key;
            rooms(i) := 1;
        end loop;
        bh_operations.create_booking(1,1,1,operation_date,passengers,rooms,row_key);
        select remaining_seats into available from bh_departure_occupancy where departure_id = 1;
    elsif test_name = 'PAYMENT' then
        select outstanding_balance into available from bh_booking_balances where booking_id = 101;
        if available <> 2100 then raise_application_error(-20292,'Run on original booking 101 with 2100 outstanding.'); end if;
        bh_operations.record_payment(3,101,operation_date,'BALANCE',available,'CASH','P2-LOCK-HOLDER',row_key);
        select outstanding_balance into available from bh_booking_balances where booking_id = 101;
    else
        raise_application_error(-20292,'Use CAPACITY or PAYMENT for the lock test.');
    end if;
    if available <> 0 then raise_application_error(-20292,'The holder did not consume the available limit.'); end if;
    dbms_output.put_line('HOLDER ' || test_name || ' has zero available in its transaction.');
end;
/

accept bh_release number prompt 'HOLDER READY — send 1 to roll back: '
rollback;
prompt HOLDER ROLLED BACK
exit success rollback
