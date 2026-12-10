-- Owner verification. Arguments: handoff booking, handoff departure, refund booking, refund departure.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define on
set echo off
set verify off
set serveroutput on
@@require_owner.sql

declare
    handoff_booking constant number := to_number('&1');
    handoff_trip constant number := to_number('&2');
    refund_booking constant number := to_number('&3');
    refund_trip constant number := to_number('&4');
    hits number;

    procedure verify(p_count number, p_expected number, p_case varchar2) is
    begin
        if p_count <> p_expected then
            raise_application_error(-20351, p_case || ' expected ' || p_expected || ' observed ' || p_count);
        end if;
        dbms_output.put_line('PASS ' || p_case || ' (' || p_count || ')');
    end;
begin
    if handoff_booking = refund_booking or handoff_trip = refund_trip then
        raise_application_error(-20351, 'Use separate handoff and refund fixtures.');
    end if;
    select count(*) into hits from booking b join bh_booking_balances v on v.booking_id=b.booking_id
     where b.booking_id=handoff_booking and b.departure_id=handoff_trip and b.staff_id=1
       and b.booking_status='CONFIRMED' and v.passenger_count=2 and v.booked_amount=2100
       and v.invoice_total=2100 and v.confirmed_paid=900 and v.outstanding_balance=1200;
    verify(hits,1,'A01-A05 same Sales booking, two travellers, invoice MYR 2100, paid 900, due 1200');
    select count(*) into hits from booking_passenger p join room_type r on r.room_type_id=p.room_type_id
      join booking b on b.booking_id=p.booking_id
     where p.booking_id=handoff_booking
       and ((p.customer_id=b.customer_id and r.room_type_name='TWIN' and p.price_at_booking=1000)
         or (p.customer_id=2 and r.room_type_name='SINGLE' and p.price_at_booking=1100));
    verify(hits,2,'A01 exact passenger and room price snapshots');
    select count(*) into hits from invoice i
     where i.booking_id=handoff_booking and i.invoice_no='P31-INV-'||handoff_trip
       and i.invoice_total=2100
       and exists (select 1 from audit_log a where a.table_name='INVOICE' and a.record_id=i.invoice_no
                     and a.action_type='INSERT' and a.staff_id=3);
    verify(hits,1,'A02 Accounts invoice and attributed audit');
    select count(*) into hits from departure d join bh_travel_readiness v on v.booking_id=handoff_booking
     where d.departure_id=handoff_trip and d.departure_status='CONFIRMED' and d.tour_leader_id=2
       and v.verified_count=2 and v.documents_ready='Y'
       and exists (select 1 from audit_log a where a.table_name='DEPARTURE'
                     and a.record_id=to_char(d.departure_id,'TM9') and a.column_name='DEPARTURE_STATUS'
                     and a.action_type='UPDATE' and a.staff_id=2);
    verify(hits,1,'A03 Operations confirmed group and finished insurance clearance');
    select count(*) into hits from insurance i join booking_passenger p
      on p.booking_id=i.booking_id and p.customer_id=i.customer_id
     where i.booking_id=handoff_booking and i.insurance_verified='Y'
       and exists (select 1 from audit_log a where a.table_name='INSURANCE'
                     and a.record_id=to_char(i.insurance_id,'TM9') and a.action_type='UPDATE' and a.staff_id=2);
    verify(hits,2,'A03 both exact passenger policy pairs verified and audited');
    select count(*) into hits from instalment_plan p
      where p.booking_id=handoff_booking and p.approved_by_staff_id=4
        and p.number_of_instalments=2 and p.agreed_plan_amount=500
        and exists (select 1 from audit_log a where a.table_name='INSTALMENT_PLAN'
                     and a.record_id=to_char(p.instalment_plan_id,'TM9') and a.action_type='INSERT' and a.staff_id=4);
    verify(hits,1,'A04 Manager plan and attributed audit');
    select count(*) into hits from payment where booking_id=handoff_booking;
    verify(hits,3,'A05 three receipts in the handoff booking');
    select count(*) into hits from payment p
      where p.booking_id=handoff_booking and p.payment_status='CONFIRMED'
        and ((p.payment_type='DEPOSIT' and p.payment_amount=300 and p.receipt_number='P31-DEP-'||handoff_trip)
          or (p.payment_type='INSTALMENT' and p.payment_amount=200 and p.receipt_number='P31-INST-'||handoff_trip)
          or (p.payment_type='BALANCE' and p.payment_amount=400 and p.receipt_number='P31-BAL-'||handoff_trip))
        and exists (select 1 from audit_log a where a.table_name='PAYMENT'
                      and a.record_id=to_char(p.payment_id,'TM9') and a.column_name='PAYMENT_STATUS'
                      and dbms_lob.substr(a.new_value,20,1)='CONFIRMED'
                      and a.staff_id=case when p.payment_type='DEPOSIT' then 1 else 3 end);
    verify(hits,3,'A05 deposit, instalment and reconciled balance actors correct');
    select count(*) into hits from bh_cancellation_summary where booking_id=handoff_booking;
    verify(hits,0,'A07 handoff booking stayed active');
    select count(*) into hits from bh_cancellation_summary c
      join bh_booking_balances b on b.booking_id=c.booking_id
      join bh_departure_occupancy d on d.departure_id=c.departure_id
     where c.booking_id=refund_booking and c.departure_id=refund_trip
       and b.booking_status='CANCELLED' and b.confirmed_paid=500 and b.outstanding_balance=0
       and c.cancellation_charge=100 and c.refundable_amount=400 and c.refund_amount=390
       and c.remaining_refundable_amount=10 and c.refund_letter_no='P31-REF-'||refund_trip and d.reserved_seats=0
       and exists (select 1 from audit_log a where a.table_name='CANCELLATION'
                     and a.record_id=to_char(c.cancellation_id,'TM9') and a.action_type='INSERT' and a.staff_id=3)
       and exists (select 1 from audit_log a where a.table_name='REFUND'
                     and a.record_id=to_char(c.refund_id,'TM9') and a.action_type='INSERT' and a.staff_id=3);
    verify(hits,1,'A07 separate Accounts cancellation, one disbursement, audit and seat release');
end;
/
exit success rollback
