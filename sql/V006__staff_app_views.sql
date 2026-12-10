prompt V006 Create the narrow projections used by the staff app

create or replace view bh_app_staff as
select s.staff_id, s.staff_name, s.username, s.password_hash, r.access_level
  from staff s join staff_role r on r.role_id = s.role_id
 where s.password_hash like 'scrypt$%' and r.access_level in ('SALES','ACCOUNTS','OPERATIONS','MANAGER')
with read only;

create or replace view bh_app_rooms as
select room_type_id, room_type_name, extra_charge from room_type
with read only;

create or replace view bh_app_leads as
select b.booking_id, c.customer_name
  from booking b join customer c on c.customer_id = b.customer_id
with read only;

create or replace view bh_app_passengers as
select p.booking_id, p.customer_id, c.customer_name, r.room_type_name, p.price_at_booking,
       i.policy_no, i.insurance_verified
  from booking_passenger p join customer c on c.customer_id = p.customer_id
  join room_type r on r.room_type_id = p.room_type_id
  left join insurance i on i.booking_id = p.booking_id and i.customer_id = p.customer_id
with read only;

create or replace view bh_app_payments as
select payment_id, booking_id, receipt_number, payment_date, payment_type, payment_amount,
       payment_method, payment_context, payment_status from payment
with read only;

create or replace view bh_app_plans as
select p.booking_id, s.staff_name approved_by, p.approval_date, p.first_instalment_due_date,
       p.number_of_instalments, p.agreed_plan_amount
  from instalment_plan p join staff s on s.staff_id = p.approved_by_staff_id
with read only;

create or replace view bh_app_flights as
select departure_id, flight_leg, flight_no, depart_datetime, arrive_datetime from flight
with read only;
