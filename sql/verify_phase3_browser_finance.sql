-- Owner-only. Pass the booking ID and departure ID from the committed browser test.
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
    verified number;
    paid number;
    amount number;
    refundable number;
    refund_paid number;
    remaining number;
    seats number;

    procedure verify(p_condition boolean, p_case varchar2) is
    begin
        if p_condition then
            dbms_output.put_line('PASS DB ' || p_case);
        else
            raise_application_error(-20307,'Failed ' || p_case);
        end if;
    end;
begin
    select count(*) into hits from instalment_plan where booking_id = booking_key and approved_by_staff_id = 4
       and number_of_instalments = 2 and agreed_plan_amount = 500;
    verify(hits = 1, 'B07: staff actor 4 approved the MYR 500 plan.');
    select count(*) into hits from departure where departure_id = departure_key and departure_status = 'CONFIRMED'
       and tour_leader_id = 2 and package_price = 1000;
    verify(hits = 1, 'B07: departure confirmed with staff actor 2 assigned as leader.');

    select count(*) into verified from insurance i join booking_passenger p
      on p.booking_id = i.booking_id and p.customer_id = i.customer_id
     where i.booking_id = booking_key and i.insurance_verified = 'Y';
    select count(*) into hits from insurance i join audit_log a
      on a.record_id = to_char(i.insurance_id,'TM9') and a.table_name = 'INSURANCE'
     where i.booking_id = booking_key and a.staff_id = 2 and a.action_type = 'UPDATE';
    verify(verified = 2 and hits = 2, 'B08: both passenger pairs have verified policies and Operations audit.');

    select count(*), min(invoice_total) into hits,amount from invoice
     where booking_id = booking_key and invoice_no = 'P3-INV-' || departure_key;
    verify(hits = 1 and amount = 2000, 'B09: one issued invoice preserves MYR 2000.');
    select count(*),sum(payment_amount) into hits,paid from payment
     where booking_id = booking_key and payment_status = 'CONFIRMED';
    verify(hits = 3 and paid = 900, 'B10: confirmed deposit, instalment and balance total MYR 900.');

    select cancellation_charge,refundable_amount,refund_amount,remaining_refundable_amount into amount,refundable,refund_paid,remaining
      from bh_cancellation_summary where booking_id = booking_key;
    verify(amount = 180 and refundable = 720 and refund_paid = 700 and remaining = 20,
           'B11/B12: assessed MYR 180, refundable MYR 720, actual MYR 700, remaining MYR 20.');

    select count(*) into hits from refund r join cancellation c on c.cancellation_id = r.cancellation_id
     where c.booking_id = booking_key;
    verify(hits = 1, 'B12: excessive refund produced no extra disbursement row.');
    select count(*) into hits from refund r join cancellation c on c.cancellation_id = r.cancellation_id
      join audit_log a on a.record_id = to_char(r.refund_id,'TM9') and a.table_name = 'REFUND'
     where c.booking_id = booking_key and a.staff_id = 3 and a.action_type = 'INSERT';
    verify(hits = 2, 'B12: Accounts actor 3 owns the two refund field audit events.');
    select reserved_seats into seats from bh_departure_occupancy where departure_id = departure_key;
    verify(seats = 0, 'B11: cancellation released both seats.');
    select count(*) into hits from user_tables;
    verify(hits = 20, 'Approved 20-table schema remains in place.');
    select count(*) into hits from user_constraints where constraint_type = 'R';
    verify(hits = 22, 'Approved 22 relationship constraints remain in place.');
end;
/
exit success rollback
