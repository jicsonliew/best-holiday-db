prompt V007 Add staff maintenance operations and focused staff views

create or replace package bh_staff_maintenance authid definer as
    procedure update_customer(p_staff number, p_customer number, p_name varchar2, p_passport varchar2,
                              p_expiry date, p_ic varchar2, p_phone varchar2);
    procedure save_package(p_staff number, p_package number, p_name varchar2, p_destination varchar2,
                           p_itinerary varchar2, p_hotel varchar2, p_meals varchar2,
                           p_air varchar2, p_admission varchar2, p_result out number);
    procedure save_departure(p_staff number, p_departure number, p_package number, p_leaves date, p_returns date,
                             p_capacity number, p_initial_price number, p_result out number);
    procedure save_flight(p_staff number, p_departure number, p_flight number, p_leg varchar2,
                          p_number varchar2, p_leaves timestamp with time zone, p_arrives timestamp with time zone);
    procedure remove_passenger(p_staff number, p_booking number, p_customer number);
    procedure add_family_member(p_staff number, p_booking number, p_customer number, p_name varchar2,
                                p_relationship varchar2, p_passport varchar2);
    procedure update_staff(p_actor number, p_staff number, p_name varchar2, p_department number, p_role number);
end bh_staff_maintenance;
/

create or replace package body bh_staff_maintenance as
    procedure require_role(p_staff number, p_roles varchar2) is
        allowed number;
    begin
        select count(*) into allowed from staff s join staff_role r on r.role_id = s.role_id
         where s.staff_id = p_staff and instr('|' || p_roles || '|', '|' || r.access_level || '|') > 0;
        if allowed = 0 then raise_application_error(-20101, 'This staff role cannot perform the operation.'); end if;
    end;

    procedure require_rule(p_valid boolean, p_message varchar2) is
    begin
        if p_valid then return; end if;
        raise_application_error(-20117, p_message);
    end;

    function n(p_value number) return varchar2 is
    begin
        return to_char(p_value, 'TM9', 'NLS_NUMERIC_CHARACTERS=''.,''');
    end;

    procedure audit_field(p_staff number, p_table varchar2, p_id varchar2, p_field varchar2,
                          p_action varchar2, p_before varchar2, p_after varchar2) is
    begin
        if p_action = 'UPDATE' and (p_before = p_after or (p_before is null and p_after is null)) then return; end if;
        insert into audit_log (staff_id,table_name,record_id,column_name,action_type,old_value,new_value)
        values (p_staff,p_table,p_id,p_field,p_action,p_before,p_after);
    end;

    procedure update_customer(p_staff number, p_customer number, p_name varchar2, p_passport varchar2,
                              p_expiry date, p_ic varchar2, p_phone varchar2) is
        previous customer%rowtype;
        conflicting number;
    begin
        savepoint staff_operation;
        require_role(p_staff, 'SALES|MANAGER');
        select * into previous from customer where customer_id = p_customer for update;
        require_rule(trim(p_name) is not null and trim(p_passport) is not null and p_expiry is not null,
                     'Enter the customer name, passport and expiry date.');
        select count(*) into conflicting from booking b join departure d on d.departure_id = b.departure_id
         where b.booking_status in ('PENDING','CONFIRMED') and d.departure_status in ('OPEN','CONFIRMED')
           and trunc(d.return_date) > trunc(p_expiry)
           and (b.customer_id = p_customer or exists (select 1 from booking_passenger p
                where p.booking_id = b.booking_id and p.customer_id = p_customer));
        require_rule(conflicting = 0, 'Passport expiry must cover existing active trips.');
        update customer set customer_name = trim(p_name), passport_number = upper(trim(p_passport)),
            passport_expiry_date = trunc(p_expiry), ic_number = upper(trim(p_ic)), phone_number = trim(p_phone)
         where customer_id = p_customer;
        audit_field(p_staff,'CUSTOMER',n(p_customer),'CUSTOMER_NAME','UPDATE',previous.customer_name,trim(p_name));
        audit_field(p_staff,'CUSTOMER',n(p_customer),'PASSPORT_NUMBER','UPDATE',previous.passport_number,upper(trim(p_passport)));
        audit_field(p_staff,'CUSTOMER',n(p_customer),'PASSPORT_EXPIRY_DATE','UPDATE',
                    to_char(previous.passport_expiry_date,'YYYY-MM-DD'),to_char(p_expiry,'YYYY-MM-DD'));
        audit_field(p_staff,'CUSTOMER',n(p_customer),'IC_NUMBER','UPDATE',previous.ic_number,upper(trim(p_ic)));
        audit_field(p_staff,'CUSTOMER',n(p_customer),'PHONE_NUMBER','UPDATE',previous.phone_number,trim(p_phone));
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Customer does not exist.');
      when others then rollback to staff_operation; raise;
    end;

    procedure save_package(p_staff number, p_package number, p_name varchar2, p_destination varchar2,
                           p_itinerary varchar2, p_hotel varchar2, p_meals varchar2,
                           p_air varchar2, p_admission varchar2, p_result out number) is
        previous tour_package%rowtype;
        action_code varchar2(6) := 'INSERT';
    begin
        savepoint staff_operation;
        require_role(p_staff, 'SALES|OPERATIONS|MANAGER');
        require_rule(trim(p_name) is not null and trim(p_destination) is not null,
                     'Enter a package name and destination.');
        if p_package is null then
            insert into tour_package(package_name,destination,itinerary,hotel_name,meals_included,
                                     air_ticket_included,admission_included)
            values(trim(p_name),trim(p_destination),p_itinerary,trim(p_hotel),trim(p_meals),p_air,p_admission)
            returning package_id into p_result;
        else
            select * into previous from tour_package where package_id = p_package for update;
            update tour_package set package_name = trim(p_name), destination = trim(p_destination),
                itinerary = p_itinerary, hotel_name = trim(p_hotel), meals_included = trim(p_meals),
                air_ticket_included = p_air, admission_included = p_admission where package_id = p_package;
            p_result := p_package;
            action_code := 'UPDATE';
        end if;
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'PACKAGE_NAME',action_code,previous.package_name,trim(p_name));
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'DESTINATION',action_code,previous.destination,trim(p_destination));
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'ITINERARY',action_code,dbms_lob.substr(previous.itinerary,2000,1),p_itinerary);
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'HOTEL_NAME',action_code,previous.hotel_name,trim(p_hotel));
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'MEALS_INCLUDED',action_code,previous.meals_included,trim(p_meals));
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'AIR_TICKET_INCLUDED',action_code,previous.air_ticket_included,p_air);
        audit_field(p_staff,'TOUR_PACKAGE',n(p_result),'ADMISSION_INCLUDED',action_code,previous.admission_included,p_admission);
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Tour package does not exist.');
      when others then rollback to staff_operation; raise;
    end;

    procedure save_departure(p_staff number, p_departure number, p_package number, p_leaves date, p_returns date,
                             p_capacity number, p_initial_price number, p_result out number) is
        previous departure%rowtype;
        activity_count number;
        reserved number;
        action_code varchar2(6) := 'INSERT';
    begin
        savepoint staff_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        require_rule(p_leaves is not null and p_returns >= p_leaves and p_capacity between 1 and 9999
                     and p_capacity = trunc(p_capacity), 'Enter a valid schedule and seat capacity.');
        if p_departure is null then
            require_role(p_staff, 'MANAGER');
            require_rule(p_capacity >= 10, 'A new departure needs at least ten seats.');
            require_rule(p_initial_price > 0 and p_initial_price = round(p_initial_price,2), 'Enter a valid initial MYR price.');
            insert into departure(package_id,departure_date,return_date,package_price,maximum_capacity)
            values(p_package,trunc(p_leaves),trunc(p_returns),p_initial_price,p_capacity)
            returning departure_id into p_result;
            audit_field(p_staff,'DEPARTURE',n(p_result),'PACKAGE_PRICE','INSERT',null,n(p_initial_price));
        else
            select * into previous from departure where departure_id = p_departure for update;
            require_rule(previous.departure_status in ('OPEN','CONFIRMED'), 'Only active departures can be edited.');
            require_rule(p_package is null and p_initial_price is null, 'Use the authorized price action for repricing.');
            if trunc(p_leaves) <> trunc(previous.departure_date) or trunc(p_returns) <> trunc(previous.return_date) then
                select (select count(*) from booking where departure_id = p_departure) +
                       (select count(*) from flight where departure_id = p_departure)
                  into activity_count from dual;
                require_rule(activity_count = 0, 'This departure already has bookings or flight legs. Ask the group how to handle rescheduling.');
            end if;
            select count(*) into reserved from booking b join booking_passenger p on p.booking_id = b.booking_id
             where b.departure_id = p_departure and b.booking_status in ('PENDING','CONFIRMED');
            require_rule(p_capacity >= greatest(previous.minimum_group_size, reserved),
                         'Capacity must cover the group minimum and all reserved seats.');
            update departure set departure_date = trunc(p_leaves), return_date = trunc(p_returns), maximum_capacity = p_capacity
             where departure_id = p_departure;
            p_result := p_departure;
            action_code := 'UPDATE';
        end if;
        audit_field(p_staff,'DEPARTURE',n(p_result),'DEPARTURE_DATE',action_code,
                    to_char(previous.departure_date,'YYYY-MM-DD'),to_char(p_leaves,'YYYY-MM-DD'));
        audit_field(p_staff,'DEPARTURE',n(p_result),'RETURN_DATE',action_code,
                    to_char(previous.return_date,'YYYY-MM-DD'),to_char(p_returns,'YYYY-MM-DD'));
        audit_field(p_staff,'DEPARTURE',n(p_result),'MAXIMUM_CAPACITY',action_code,n(previous.maximum_capacity),n(p_capacity));
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Departure does not exist.');
      when others then rollback to staff_operation; raise;
    end;

    procedure save_flight(p_staff number, p_departure number, p_flight number, p_leg varchar2,
                          p_number varchar2, p_leaves timestamp with time zone, p_arrives timestamp with time zone) is
        trip departure%rowtype;
        previous flight%rowtype;
        flight_key number := p_flight;
        action_code varchar2(6) := 'INSERT';
    begin
        savepoint staff_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        select * into trip from departure where departure_id = p_departure for update;
        require_rule(trip.departure_status in ('OPEN','CONFIRMED'), 'Only active departures can change flight details.');
        require_rule(p_leg in ('OUTBOUND','RETURN') and trim(p_number) is not null and p_arrives > p_leaves,
                     'Choose the flight leg and enter arrival after departure, including timezone offsets.');
        if p_flight is null then
            insert into flight(departure_id,flight_leg,flight_no,depart_datetime,arrive_datetime)
            values(p_departure,p_leg,upper(trim(p_number)),p_leaves,p_arrives) returning flight_id into flight_key;
        else
            select * into previous from flight where flight_id = p_flight and departure_id = p_departure for update;
            update flight set flight_leg = p_leg, flight_no = upper(trim(p_number)),
                depart_datetime = p_leaves, arrive_datetime = p_arrives where flight_id = p_flight;
            action_code := 'UPDATE';
        end if;
        audit_field(p_staff,'FLIGHT',n(flight_key),'FLIGHT_LEG',action_code,previous.flight_leg,p_leg);
        audit_field(p_staff,'FLIGHT',n(flight_key),'FLIGHT_NO',action_code,previous.flight_no,upper(trim(p_number)));
        audit_field(p_staff,'FLIGHT',n(flight_key),'DEPART_DATETIME',action_code,
                    to_char(previous.depart_datetime,'YYYY-MM-DD HH24:MI TZH:TZM'),to_char(p_leaves,'YYYY-MM-DD HH24:MI TZH:TZM'));
        audit_field(p_staff,'FLIGHT',n(flight_key),'ARRIVE_DATETIME',action_code,
                    to_char(previous.arrive_datetime,'YYYY-MM-DD HH24:MI TZH:TZM'),to_char(p_arrives,'YYYY-MM-DD HH24:MI TZH:TZM'));
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Departure or flight leg does not exist.');
      when others then rollback to staff_operation; raise;
    end;

    -- Take the same departure-first lock as BH_OPERATIONS to serialize writes to a booking.
    procedure lock_active_booking(p_booking number) is
        trip number;
        trip_state departure.departure_status%type;
        booking_state booking.booking_status%type;
    begin
        select departure_id into trip from booking where booking_id = p_booking;
        select departure_status into trip_state from departure where departure_id = trip for update;
        select booking_status into booking_state from booking where booking_id = p_booking for update;
        require_rule(trip_state in ('OPEN','CONFIRMED') and booking_state in ('PENDING','CONFIRMED'),
                     'Booking and departure must be active.');
    end;

    procedure remove_passenger(p_staff number, p_booking number, p_customer number) is
        passenger_room number;
        blockers number;
    begin
        savepoint staff_operation;
        require_role(p_staff, 'SALES|MANAGER');
        lock_active_booking(p_booking);
        select room_type_id into passenger_room from booking_passenger where booking_id = p_booking and customer_id = p_customer;
        select (select count(*) from invoice where booking_id = p_booking) +
               (select count(*) from instalment_plan where booking_id = p_booking) +
               (select count(*) from payment where booking_id = p_booking and payment_status in ('PENDING','CONFIRMED')) +
               (select count(*) from insurance where booking_id = p_booking and customer_id = p_customer)
          into blockers from dual;
        require_rule(blockers = 0, 'Passenger removal is available before pending or confirmed payment, invoicing, plan approval and insurance.');
        select count(*) into blockers from booking_passenger where booking_id = p_booking;
        require_rule(blockers > 1, 'A booking must retain at least one passenger.');
        delete from booking_passenger where booking_id = p_booking and customer_id = p_customer;
        audit_field(p_staff,'BOOKING_PASSENGER',n(p_booking)||'/'||n(p_customer),'ROOM_TYPE_ID','DELETE',n(passenger_room),null);
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Booking passenger does not exist.');
      when others then rollback to staff_operation; raise;
    end;

    procedure add_family_member(p_staff number, p_booking number, p_customer number, p_name varchar2,
                                p_relationship varchar2, p_passport varchar2) is
        policy_id number;
        verified insurance.insurance_verified%type;
        family_id number;
        existing number;
    begin
        savepoint staff_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        lock_active_booking(p_booking);
        select insurance_id, insurance_verified into policy_id, verified from insurance
         where booking_id = p_booking and customer_id = p_customer;
        require_rule(verified = 'N', 'Add family members before verifying this passenger policy.');
        require_rule(trim(p_name) is not null,'Enter the covered family member name.');
        select count(*) into existing from insurance_family_member
         where insurance_id = policy_id
           and ((p_passport is not null and passport_number = upper(trim(p_passport)))
             or (upper(member_name) = upper(trim(p_name)) and decode(upper(relationship),upper(trim(p_relationship)),1,0) = 1
                 and decode(passport_number,upper(trim(p_passport)),1,0) = 1));
        require_rule(existing = 0, 'This family member is already linked to the policy.');
        insert into insurance_family_member(insurance_id,member_name,relationship,passport_number)
        values(policy_id,trim(p_name),trim(p_relationship),upper(trim(p_passport)))
        returning family_member_id into family_id;
        audit_field(p_staff,'INSURANCE_FAMILY_MEMBER',n(family_id),'INSURANCE_ID','INSERT',null,n(policy_id));
        audit_field(p_staff,'INSURANCE_FAMILY_MEMBER',n(family_id),'MEMBER_NAME','INSERT',null,trim(p_name));
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Link a policy to this booking passenger first.');
      when others then rollback to staff_operation; raise;
    end;

    procedure update_staff(p_actor number, p_staff number, p_name varchar2, p_department number, p_role number) is
        previous staff%rowtype;
        supported number;
    begin
        savepoint staff_operation;
        require_role(p_actor, 'MANAGER');
        select * into previous from staff where staff_id = p_staff for update;
        require_rule(p_actor <> p_staff or p_role = previous.role_id, 'Ask another manager to change your own role.');
        require_rule(trim(p_name) is not null, 'Enter a staff name.');
        select count(*) into supported from staff_role where role_id = p_role
          and access_level in ('SALES','OPERATIONS','ACCOUNTS','MANAGER');
        require_rule(supported = 1, 'Choose a staff app access role.');
        update staff set staff_name = trim(p_name), department_id = p_department, role_id = p_role
         where staff_id = p_staff;
        audit_field(p_actor,'STAFF',n(p_staff),'STAFF_NAME','UPDATE',previous.staff_name,trim(p_name));
        audit_field(p_actor,'STAFF',n(p_staff),'DEPARTMENT_ID','UPDATE',n(previous.department_id),n(p_department));
        audit_field(p_actor,'STAFF',n(p_staff),'ROLE_ID','UPDATE',n(previous.role_id),n(p_role));
    exception when no_data_found then
        rollback to staff_operation;
        raise_application_error(-20102,'Staff record does not exist.');
      when others then rollback to staff_operation; raise;
    end;
end bh_staff_maintenance;
/

create or replace view bh_app_tours as
select package_id, package_name, destination, dbms_lob.substr(itinerary,2000,1) itinerary,
       hotel_name, meals_included, air_ticket_included, admission_included from tour_package
with read only;

create or replace view bh_app_schedule as
select departure_id, package_id, return_date, package_price, minimum_group_size, tour_leader_min_size from departure
with read only;

create or replace view bh_app_family as
select i.booking_id, i.customer_id, f.family_member_id, f.member_name, f.relationship, f.passport_number
  from insurance_family_member f join insurance i on i.insurance_id = f.insurance_id
with read only;

create or replace view bh_app_audit as
select a.audit_id, a.staff_id, s.staff_name, a.table_name, a.record_id, a.column_name, a.action_type,
       dbms_lob.substr(a.old_value,240,1) old_value, dbms_lob.substr(a.new_value,240,1) new_value,
       a.action_datetime
  from audit_log a join staff s on s.staff_id = a.staff_id
with read only;

create or replace view bh_app_staff_directory as
select s.staff_id, s.staff_name, s.username, s.department_id, d.department_name, s.role_id, r.role_name
  from staff s join department d on d.department_id = s.department_id
  join staff_role r on r.role_id = s.role_id
with read only;

create or replace view bh_app_departments as
select department_id, department_name from department
with read only;

create or replace view bh_app_roles as
select role_id, role_name from staff_role where access_level in ('SALES','OPERATIONS','ACCOUNTS','MANAGER')
with read only;


create or replace view bh_app_agents as
select agent_id, agent_name from agent with read only;

create or replace view bh_app_flights as
select departure_id, flight_leg, flight_no, depart_datetime, arrive_datetime, flight_id from flight
with read only;
