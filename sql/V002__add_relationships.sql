prompt V002 Add the 22 approved foreign keys with ALTER TABLE

alter table departure add constraint fk_departure_package
    foreign key (package_id) references tour_package (package_id);
alter table flight add constraint fk_flight_departure
    foreign key (departure_id) references departure (departure_id);
alter table departure add constraint fk_departure_tour_leader
    foreign key (tour_leader_id) references staff (staff_id);
alter table booking add constraint fk_booking_departure
    foreign key (departure_id) references departure (departure_id);
alter table booking add constraint fk_booking_customer
    foreign key (customer_id) references customer (customer_id);
alter table booking add constraint fk_booking_staff
    foreign key (staff_id) references staff (staff_id);
alter table booking add constraint fk_booking_agent
    foreign key (agent_id) references agent (agent_id);
alter table booking_passenger add constraint fk_passenger_booking
    foreign key (booking_id) references booking (booking_id);
alter table booking_passenger add constraint fk_passenger_customer
    foreign key (customer_id) references customer (customer_id);
alter table booking_passenger add constraint fk_passenger_room
    foreign key (room_type_id) references room_type (room_type_id);
alter table insurance add constraint fk_insurance_passenger
    foreign key (booking_id, customer_id)
    references booking_passenger (booking_id, customer_id);
alter table insurance_family_member add constraint fk_family_member_insurance
    foreign key (insurance_id) references insurance (insurance_id);
alter table payment add constraint fk_payment_booking
    foreign key (booking_id) references booking (booking_id);
alter table instalment_plan add constraint fk_instalment_plan_booking
    foreign key (booking_id) references booking (booking_id);
alter table invoice add constraint fk_invoice_booking
    foreign key (booking_id) references booking (booking_id);
alter table cancellation add constraint fk_cancellation_booking
    foreign key (booking_id) references booking (booking_id);
alter table cancellation add constraint fk_cancellation_policy
    foreign key (policy_id) references cancellation_policy (policy_id);
alter table refund add constraint fk_refund_cancellation
    foreign key (cancellation_id) references cancellation (cancellation_id);
alter table staff add constraint fk_staff_department
    foreign key (department_id) references department (department_id);
alter table staff add constraint fk_staff_role
    foreign key (role_id) references staff_role (role_id);
alter table audit_log add constraint fk_audit_staff
    foreign key (staff_id) references staff (staff_id);
alter table instalment_plan add constraint fk_instalment_plan_staff
    foreign key (approved_by_staff_id) references staff (staff_id);
