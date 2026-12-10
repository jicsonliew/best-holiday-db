-- Fictional fixtures for the disposable coursework database. Run once after a clean build.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set define off
set autocommit off

@@require_owner.sql

insert into department (department_id, department_name) values (1, 'Sales');
insert into department (department_id, department_name) values (2, 'Operations');
insert into department (department_id, department_name) values (3, 'Accounts');
insert into department (department_id, department_name) values (4, 'Management');

insert into staff_role (role_id, role_name, access_level) values (1, 'Sales Officer', 'SALES');
insert into staff_role (role_id, role_name, access_level) values (2, 'Tour Coordinator', 'OPERATIONS');
insert into staff_role (role_id, role_name, access_level) values (3, 'Accounts Officer', 'ACCOUNTS');
insert into staff_role (role_id, role_name, access_level) values (4, 'Manager', 'MANAGER');

-- Placeholders deliberately cannot authenticate as app accounts.
insert into staff (staff_id, department_id, role_id, staff_name, username, password_hash)
values (1, 1, 1, 'Mira Example', 'demo_sales', '!DISABLED!');
insert into staff (staff_id, department_id, role_id, staff_name, username, password_hash)
values (2, 2, 2, 'Rafi Example', 'demo_ops', '!DISABLED!');
insert into staff (staff_id, department_id, role_id, staff_name, username, password_hash)
values (3, 3, 3, 'Ava Example', 'demo_accounts', '!DISABLED!');
insert into staff (staff_id, department_id, role_id, staff_name, username, password_hash)
values (4, 4, 4, 'Nico Example', 'demo_manager', '!DISABLED!');

insert into tour_package (
    package_id, package_name, destination, itinerary, hotel_name, meals_included,
    air_ticket_included, admission_included
) values (
    1, 'Example Harbour and Highlands', 'Taipei, Taiwan',
    'Day 1 arrival and harbour walk. Day 2 highlands and museum. Day 3 return.',
    'Example Harbour Hotel', 'Breakfast, lunch and dinner', 'Y', 'Y'
);

insert into departure (
    departure_id, package_id, tour_leader_id, departure_date, return_date,
    package_price, maximum_capacity, departure_status
) values (1, 1, null, date '2030-04-10', date '2030-04-12', 1600, 24, 'CONFIRMED');
insert into departure (
    departure_id, package_id, tour_leader_id, departure_date, return_date,
    package_price, maximum_capacity, departure_status
) values (2, 1, null, date '2030-05-08', date '2030-05-10', 1750, 22, 'OPEN');

insert into flight (flight_id, departure_id, flight_leg, flight_no, depart_datetime, arrive_datetime)
values (1, 1, 'OUTBOUND', 'ZZ801', timestamp '2030-04-10 08:00:00 +08:00', timestamp '2030-04-10 12:45:00 +08:00');
insert into flight (flight_id, departure_id, flight_leg, flight_no, depart_datetime, arrive_datetime)
values (2, 1, 'RETURN', 'ZZ802', timestamp '2030-04-12 16:00:00 +08:00', timestamp '2030-04-12 20:40:00 +08:00');

insert into room_type (room_type_id, room_type_name, description, extra_charge)
values (1, 'TWIN', 'Twin sharing', 0);
insert into room_type (room_type_id, room_type_name, description, extra_charge)
values (2, 'DOUBLE', 'Double bed', 0);
insert into room_type (room_type_id, room_type_name, description, extra_charge)
values (3, 'TRIPLE', 'Triple sharing', 0);
insert into room_type (room_type_id, room_type_name, description, extra_charge)
values (4, 'SINGLE', 'Single occupancy', 100);

insert into agent (agent_id, agent_name, contact_number)
values (1, 'Example Trail Travel', null);

insert into customer (customer_id, customer_name, ic_number, passport_number, passport_expiry_date)
values (1, 'Ari Sample', 'DEMO-IC-001', 'DEMO-PASS-001', date '2033-01-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (2, 'Bo Sample', 'DEMO-PASS-002', date '2034-02-28');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (3, 'Cam Sample', 'DEMO-PASS-003', date '2035-03-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (4, 'Dee Sample', 'DEMO-PASS-004', date '2033-04-30');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (5, 'Eli Sample', 'DEMO-PASS-005', date '2033-05-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (6, 'Flo Sample', 'DEMO-PASS-006', date '2033-06-30');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (7, 'Gio Sample', 'DEMO-PASS-007', date '2033-07-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (8, 'Hana Sample', 'DEMO-PASS-008', date '2033-08-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (9, 'Ira Sample', 'DEMO-PASS-009', date '2033-09-30');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (10, 'Jo Sample', 'DEMO-PASS-010', date '2033-10-31');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (11, 'Kai Sample', 'DEMO-PASS-011', date '2033-11-30');
insert into customer (customer_id, customer_name, passport_number, passport_expiry_date)
values (12, 'Lou Sample', 'DEMO-PASS-012', date '2033-12-31');

insert into booking (booking_id, customer_id, departure_id, staff_id, booking_date, booking_status)
values (101, 1, 1, 1, date '2030-01-15', 'CONFIRMED');
insert into booking (booking_id, customer_id, departure_id, staff_id, booking_date, booking_status)
values (102, 3, 1, 1, date '2030-02-10', 'CANCELLED');
insert into booking (booking_id, customer_id, departure_id, staff_id, booking_date, booking_status)
values (103, 4, 2, 1, date '2030-03-20', 'PENDING');
insert into booking (booking_id, customer_id, departure_id, staff_id, agent_id, booking_date, booking_status)
values (104, 5, 1, 1, 1, date '2030-03-01', 'CONFIRMED');

insert into booking_passenger values (101, 1, 1, 1600);
insert into booking_passenger values (101, 2, 4, 1700);
insert into booking_passenger values (102, 3, 2, 1600);
insert into booking_passenger values (103, 4, 1, 1750);
insert into booking_passenger values (104, 5, 3, 1600);
insert into booking_passenger values (104, 6, 3, 1600);
insert into booking_passenger values (104, 7, 3, 1600);
insert into booking_passenger values (104, 8, 3, 1600);
insert into booking_passenger values (104, 9, 3, 1600);
insert into booking_passenger values (104, 10, 3, 1600);
insert into booking_passenger values (104, 11, 2, 1600);
insert into booking_passenger values (104, 12, 2, 1600);

insert into insurance (insurance_id, booking_id, customer_id, policy_no, insurance_verified)
values (1, 101, 1, 'DEMO-POL-001', 'Y');
insert into insurance (insurance_id, booking_id, customer_id, policy_no)
values (2, 101, 2, 'DEMO-POL-002');
insert into insurance_family_member (family_member_id, insurance_id, member_name, relationship, passport_number)
values (1, 1, 'Uma Sample', 'Child', 'DEMO-FAMILY-PASS-001');

insert into instalment_plan (
    instalment_plan_id, booking_id, approved_by_staff_id, approval_date,
    first_instalment_due_date, number_of_instalments, agreed_plan_amount
) values (1, 101, 4, date '2030-01-15', date '2030-02-15', 4, 2800);

insert into payment (
    payment_id, booking_id, receipt_number, payment_date, payment_type,
    payment_amount, payment_method, payment_context, payment_status
) values (1, 101, 'DEMO-REC-001', date '2030-01-15', 'DEPOSIT', 500, 'BANK_TRANSFER', 'STANDARD', 'CONFIRMED');
insert into payment (
    payment_id, booking_id, receipt_number, payment_date, payment_type,
    payment_amount, payment_method, payment_context, payment_status
) values (2, 101, 'DEMO-REC-002', date '2030-02-15', 'INSTALMENT', 700, 'BANK_TRANSFER', 'STANDARD', 'CONFIRMED');
insert into payment (
    payment_id, booking_id, receipt_number, payment_date, payment_type,
    payment_amount, payment_method, payment_context, payment_status
) values (3, 102, 'DEMO-REC-003', date '2030-02-10', 'DEPOSIT', 600, 'CASH', 'STANDARD', 'CONFIRMED');
insert into payment (
    payment_id, booking_id, payment_date, payment_type, payment_amount, payment_method
) values (4, 103, date '2030-03-20', 'DEPOSIT', 500, 'CHEQUE');
insert into payment (
    payment_id, booking_id, receipt_number, payment_date, payment_type,
    payment_amount, payment_method, payment_context, payment_status
) values (5, 104, 'DEMO-REC-005', date '2030-03-01', 'DEPOSIT', 2000, 'CREDIT_CARD', 'TRAVEL_FAIR', 'CONFIRMED');
insert into payment (
    payment_id, booking_id, receipt_number, payment_date, payment_type,
    payment_amount, payment_method, payment_context, payment_status
) values (6, 104, 'DEMO-REC-006', date '2030-03-10', 'BALANCE', 10800, 'BANK_TRANSFER', 'STANDARD', 'CONFIRMED');

insert into invoice (invoice_no, booking_id, issue_date, terms_version, invoice_total)
values ('DEMO-INV-101', 101, date '2030-01-15', 'DEMO-V1', 3300);
insert into invoice (invoice_no, booking_id, issue_date, terms_version, invoice_total)
values ('DEMO-INV-102', 102, date '2030-02-10', 'DEMO-V1', 1600);
insert into invoice (invoice_no, booking_id, issue_date, terms_version, invoice_total)
values ('DEMO-INV-104', 104, date '2030-03-01', 'DEMO-V1', 12800);

-- Fictional inclusive tiers. A null upper bound is open-ended.
insert into cancellation_policy values (1, 0, 6, 75);
insert into cancellation_policy values (2, 7, 14, 40);
insert into cancellation_policy values (3, 15, 29, 20);
insert into cancellation_policy values (4, 30, null, 5);

insert into cancellation (
    cancellation_id, booking_id, policy_id, cancellation_date,
    cancellation_reason, cancellation_charge, refundable_amount
) values (1, 102, 3, date '2030-03-22', 'Fictional schedule conflict', 120, 480);
insert into refund (refund_id, cancellation_id, refund_date, refund_amount, refund_letter_no)
values (1, 1, date '2030-03-25', 480, 'DEMO-REF-001');

insert into audit_log (
    audit_id, staff_id, table_name, record_id, column_name, action_type, old_value, new_value, action_datetime
) values (
    1, 3, 'BOOKING', '102', 'BOOKING_STATUS', 'UPDATE', 'CONFIRMED', 'CANCELLED',
    timestamp '2030-03-22 10:00:00 +08:00'
);

commit;
prompt BEST_HOLIDAY fictional fixtures committed.
exit success rollback
