-- Owner-only verification of the rows committed by the browser. Pass booking ID then departure ID.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set verify off
set echo off
set define on
set serveroutput on size unlimited

@@require_owner.sql

declare
    booking_key number := '&1';
    departure_key number := '&2';
    hits number;
    paid number;
    due number;
    occupation number;
begin
    select count(*) into hits
      from booking where booking_id = booking_key and departure_id = departure_key
       and staff_id = 1 and booking_status = 'CONFIRMED';
    if hits <> 1 then raise_application_error(-20306,'Expected one Sales booking with a confirmed deposit.'); end if;
    select count(*) into hits from booking_passenger where booking_id = booking_key;
    if hits <> 2 then raise_application_error(-20306,'Expected two committed passenger rows.'); end if;
    select count(*) into hits from payment where booking_id = booking_key and payment_type = 'DEPOSIT'
      and payment_status = 'CONFIRMED' and payment_amount = 300 and receipt_number = 'P3-DEP-' || departure_key;
    if hits <> 1 then raise_application_error(-20306,'Expected the successful browser deposit.'); end if;
    select confirmed_paid,outstanding_balance into paid,due
      from bh_booking_balances where booking_id = booking_key;
    if paid <> 300 or due <> 1700 then raise_application_error(-20306,'Unexpected balance view values.'); end if;
    dbms_output.put_line('PASS DB B03: booking ' || booking_key || ' has two committed passengers, a MYR 300 deposit and MYR 1700 outstanding.');

    select count(*) into hits from audit_log a
      join payment p on a.record_id = to_char(p.payment_id,'TM9')
     where p.booking_id = booking_key and a.staff_id = 1 and a.table_name = 'PAYMENT' and a.action_type = 'INSERT';
    if hits <> 2 then raise_application_error(-20306,'Expected two actor-attributed payment field events.'); end if;
    select count(*) into hits from audit_log where table_name = 'BOOKING_PASSENGER' and staff_id = 1
       and record_id like booking_key || '/%' and action_type = 'INSERT';
    if hits <> 4 then raise_application_error(-20306,'Expected four passenger field events.'); end if;
    select count(*) into hits from audit_log where table_name = 'BOOKING' and staff_id = 1
       and record_id = to_char(booking_key,'TM9') and column_name = 'BOOKING_STATUS';
    if hits <> 2 then raise_application_error(-20306,'Expected booking creation and confirmation audit.'); end if;
    dbms_output.put_line('PASS DB B03: Sales actor 1 owns the booking, passenger and payment audit events.');

    select count(*) into hits from payment where booking_id = booking_key;
    if hits <> 1 then raise_application_error(-20306,'Rejected payment should leave no extra row.'); end if;
    select count(*) into hits from booking where departure_id = departure_key;
    select reserved_seats into occupation from bh_departure_occupancy where departure_id = departure_key;
    if hits <> 1 or occupation <> 2 then raise_application_error(-20306,'Over-capacity booking should leave no rows.'); end if;
    select count(*) into hits from departure where departure_id = departure_key and package_price = 1000;
    if hits <> 1 then raise_application_error(-20306,'Unauthorized manager action changed the departure price.'); end if;
    select count(*) into hits from audit_log where table_name='DEPARTURE'
      and record_id = to_char(departure_key,'TM9') and column_name='PACKAGE_PRICE';
    if hits <> 0 then raise_application_error(-20306,'Unauthorized manager action wrote an audit row.'); end if;
    dbms_output.put_line('PASS DB B04–B06: one payment, one booking, two seats, original price, no unauthorized price audit.');
end;
/
exit success rollback
