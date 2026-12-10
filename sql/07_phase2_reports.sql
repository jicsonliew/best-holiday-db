whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
set linesize 175
set pagesize 100
set null '(none)'

@@require_owner.sql

column departure_status format a12
column booking_status format a12
column refund_letter_no format a17
column invoice_no format a17
column receipt_number format a18
column payment_type format a12
column customer_name format a22
column passport_number format a18
column flight_leg format a9
column flight_no format a9
column terms_version format a14
column issue_date format a10
column departure_date format a14
column depart_datetime format a24
column arrive_datetime format a24
column group_minimum_met format a9 heading 'MIN MET'
column leader_required format a9 heading 'NEED LEAD'
column documents_ready format a9 heading 'DOC READY'

prompt Departure occupancy and capacity
select departure_id, departure_status, maximum_capacity, reserved_seats, confirmed_passengers,
       remaining_seats, group_minimum_met, leader_required
  from bh_departure_occupancy order by departure_id;

prompt Outstanding balances with a confirmed deposit — correlated EXISTS
select b.booking_id, b.passenger_count, b.booked_amount, b.invoice_total, b.first_deposit,
       b.confirmed_paid, b.outstanding_balance
  from bh_booking_balances b
 where b.outstanding_balance > 0
   and exists (
       select 1 from payment p where p.booking_id = b.booking_id
        and p.payment_type = 'DEPOSIT' and p.payment_status = 'CONFIRMED'
   )
 order by b.booking_id;

prompt Cancellation assessment and actual refund
select booking_id, policy_id, cancellation_charge, refundable_amount, refund_amount,
       remaining_refundable_amount, refund_letter_no
  from bh_cancellation_summary order by booking_id;

prompt Invoice headers
select invoice_no, booking_id, customer_name, passport_number, to_char(issue_date,'YYYY-MM-DD') issue_date,
       to_char(departure_date,'YYYY-MM-DD') departure_date, invoice_total,
       terms_version, confirmed_paid, outstanding_balance
  from bh_invoice_details order by invoice_no;

prompt Invoice flight legs
select i.invoice_no, f.flight_leg, f.flight_no, to_char(f.depart_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') depart_datetime,
       to_char(f.arrive_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') arrive_datetime
  from bh_invoice_details i join flight f on f.departure_id = i.departure_id
 order by i.invoice_no, f.depart_datetime;

prompt Invoice-linked confirmed receipts
select i.invoice_no, p.receipt_number, p.payment_type, p.payment_amount
  from bh_invoice_details i join payment p on p.booking_id = i.booking_id
 where p.payment_status = 'CONFIRMED'
 order by i.invoice_no, p.payment_date, p.payment_id;

prompt Travel document readiness
select booking_id, passenger_count, verified_count, documents_ready
  from bh_travel_readiness order by booking_id;

exit success rollback
