prompt V005 Create Phase 2 report views

create or replace view bh_departure_occupancy as
with passenger_counts as (
    select b.departure_id, count(*) reserved_seats,
           count(case when b.booking_status = 'CONFIRMED' then 1 end) confirmed_passengers
      from booking b join booking_passenger p on p.booking_id = b.booking_id
     where b.booking_status in ('PENDING','CONFIRMED')
     group by b.departure_id
)
select d.departure_id, tp.package_name, d.departure_date, d.departure_status, d.maximum_capacity,
       nvl(pc.reserved_seats,0) reserved_seats, nvl(pc.confirmed_passengers,0) confirmed_passengers,
       d.maximum_capacity - nvl(pc.reserved_seats,0) remaining_seats,
       case when nvl(pc.confirmed_passengers,0) >= d.minimum_group_size then 'Y' else 'N' end group_minimum_met,
       case when nvl(pc.confirmed_passengers,0) >= d.tour_leader_min_size then 'Y' else 'N' end leader_required,
       d.tour_leader_id
  from departure d join tour_package tp on tp.package_id = d.package_id
  left join passenger_counts pc on pc.departure_id = d.departure_id;

create or replace view bh_booking_balances as
with passenger_totals as (
    select booking_id, count(*) passenger_count, sum(price_at_booking) booked_amount
      from booking_passenger group by booking_id
), confirmed_payments as (
    select booking_id, sum(payment_amount) confirmed_paid
      from payment where payment_status = 'CONFIRMED' group by booking_id
), first_deposits as (
    select booking_id, min(payment_amount) keep (dense_rank first order by payment_date, payment_id) first_deposit
      from payment where payment_status = 'CONFIRMED' and payment_type = 'DEPOSIT'
     group by booking_id
)
select b.booking_id, b.customer_id, b.departure_id, b.booking_status, b.booking_date,
       nvl(pt.passenger_count,0) passenger_count, nvl(pt.booked_amount,0) booked_amount,
       i.invoice_no, i.invoice_total, nvl(fd.first_deposit,0) first_deposit,
       nvl(cp.confirmed_paid,0) confirmed_paid,
       case when b.booking_status = 'CANCELLED' then 0
            else coalesce(i.invoice_total,pt.booked_amount,0) - nvl(cp.confirmed_paid,0) end outstanding_balance
  from booking b
  left join passenger_totals pt on pt.booking_id = b.booking_id
  left join confirmed_payments cp on cp.booking_id = b.booking_id
  left join first_deposits fd on fd.booking_id = b.booking_id
  left join invoice i on i.booking_id = b.booking_id;

create or replace view bh_cancellation_summary as
select c.cancellation_id, c.booking_id, b.departure_id, c.cancellation_date, c.policy_id,
       c.cancellation_charge, c.refundable_amount,
       r.refund_id, r.refund_date, r.refund_amount, r.refund_letter_no,
       c.refundable_amount - nvl(r.refund_amount,0) remaining_refundable_amount
  from cancellation c join booking b on b.booking_id = c.booking_id
  left join refund r on r.cancellation_id = c.cancellation_id;

create or replace view bh_invoice_details as
select i.invoice_no, i.booking_id, i.issue_date, i.terms_version, i.invoice_total,
       c.customer_name, c.passport_number, c.passport_expiry_date, b.booking_date,
       d.departure_id, d.departure_date, d.return_date, t.package_name,
       bb.first_deposit, bb.confirmed_paid, bb.outstanding_balance
  from invoice i join booking b on b.booking_id = i.booking_id
  join customer c on c.customer_id = b.customer_id
  join departure d on d.departure_id = b.departure_id
  join tour_package t on t.package_id = d.package_id
  join bh_booking_balances bb on bb.booking_id = b.booking_id;

create or replace view bh_travel_readiness as
with insurance_counts as (
    select bp.booking_id, count(*) passenger_count,
           count(case when i.insurance_verified = 'Y' then 1 end) verified_count
      from booking_passenger bp
      left join insurance i on i.booking_id = bp.booking_id and i.customer_id = bp.customer_id
     group by bp.booking_id
)
select b.booking_id, nvl(ic.passenger_count,0) passenger_count, nvl(ic.verified_count,0) verified_count,
       case when b.booking_status = 'CONFIRMED' and d.departure_status = 'CONFIRMED'
                  and ic.passenger_count > 0 and ic.passenger_count = ic.verified_count
            then 'Y' else 'N' end documents_ready
  from booking b join departure d on d.departure_id = b.departure_id
  left join insurance_counts ic on ic.booking_id = b.booking_id;
