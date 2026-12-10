-- Four statements for the live demonstration. Run against the fictional seed.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set serveroutput on
set define off
set echo off
set autocommit off
set linesize 155
set pagesize 100
column refund_letter_no format a18

prompt 1. Seats held, confirmed passengers and remaining capacity
select departure_id, reserved_seats, confirmed_passengers, remaining_seats
  from bh_departure_occupancy where departure_id in (1,2) order by departure_id;

prompt 2. Create a booking with a passenger and confirmed deposit in one transaction
declare
    demo_booking number;
    status_value booking.booking_status%type;
    paid number;
    due number;
begin
    savepoint before_demo_booking;
    bh_operations.create_booking(1,5,2,date '2030-04-02',
        sys.odcinumberlist(5),sys.odcinumberlist(1),demo_booking,
        p_deposit_amount => 300,p_deposit_receipt => 'P2-VIDEO-DEPOSIT');
    select booking_status,confirmed_paid,outstanding_balance into status_value,paid,due
      from bh_booking_balances where booking_id=demo_booking;
    dbms_output.put_line('Booking ' || demo_booking || ' ' || status_value || ', paid ' || paid || ', due ' || due);
    rollback to before_demo_booking;
exception
    when others then
        rollback to before_demo_booking;
        raise;
end;
/

prompt 3. Outstanding invoice balance for a booking with a confirmed deposit
select b.booking_id,b.invoice_total,b.confirmed_paid,b.outstanding_balance
  from bh_booking_balances b
 where b.booking_id=101
   and exists (
       select 1 from payment p where p.booking_id=b.booking_id
          and p.payment_type='DEPOSIT' and p.payment_status='CONFIRMED'
   );

prompt 4. Assessed charge, refundable amount and actual disbursement
select booking_id,cancellation_charge,refundable_amount,refund_amount,refund_letter_no
  from bh_cancellation_summary where booking_id=102;

exit success rollback
