-- Owner verification after the browser suites. Pass package, departure, customer, revised booking and finance booking IDs.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set echo off
set verify off
set serveroutput on size unlimited
set define on
@@require_owner.sql

declare
    tour constant number := to_number('&1');
    trip constant number := to_number('&2');
    customer_key constant number := to_number('&3');
    revised_booking constant number := to_number('&4');
    finance_booking constant number := to_number('&5');
    found number;

    procedure check_case(p_count number, p_expected number, p_case varchar2) is
    begin
        if p_count <> p_expected then
            raise_application_error(-20341, 'Unexpected result: ' || p_case || ', observed ' || p_count);
        end if;
        dbms_output.put_line('PASS ' || p_case || ' (' || p_count || ')');
    end;
begin
    select count(*) into found from customer c where c.customer_id = customer_key and c.phone_number = '0300000000'
      and exists (select 1 from audit_log a where a.table_name = 'CUSTOMER' and a.record_id = to_char(c.customer_id,'TM9')
                  and a.column_name = 'PHONE_NUMBER' and a.staff_id = 1 and dbms_lob.substr(a.new_value,30,1) = c.phone_number);
    check_case(found,1,'O13 Customer contact and attributed Sales update');

    select count(*) into found from tour_package where package_id = tour
      and dbms_lob.substr(itinerary,100,1) = 'Day 1: fictional coastal tour.';
    check_case(found,1,'O14 Package itinerary saved');
    select count(*) into found from departure d join bh_departure_occupancy o on o.departure_id=d.departure_id
      where d.departure_id=trip and d.package_id=tour and d.maximum_capacity=22 and d.package_price=875
        and o.reserved_seats=1 and o.confirmed_passengers=0;
    check_case(found,1,'O15 Schedule capacity, manager price and released seat');

    select count(*) into found from flight f where f.departure_id=trip and f.flight_no='BH906'
      and f.depart_datetime=timestamp '2031-12-10 08:00:00 +08:00' and f.arrive_datetime=timestamp '2031-12-10 11:00:00 +08:00'
      and exists (select 1 from audit_log a where a.table_name='FLIGHT' and a.column_name='FLIGHT_NO'
                    and a.record_id=to_char(f.flight_id,'TM9') and a.staff_id=2
                    and dbms_lob.substr(a.old_value,16,1)='BH905' and dbms_lob.substr(a.new_value,16,1)='BH906');
    check_case(found,1,'O16 Flight offsets and Operations audit');
    select count(*) into found from flight where departure_id=trip;
    check_case(found,1,'O17 Rejected flight left no extra row');

    select count(*) into found from booking b join booking_passenger p on p.booking_id=b.booking_id
     where b.booking_id=revised_booking and b.departure_id=trip and b.agent_id=1 and p.customer_id=customer_key;
    check_case(found,1,'O18 Agent booking retains the correct remaining passenger');
    select count(*) into found from audit_log where table_name='BOOKING_PASSENGER' and action_type='DELETE'
      and record_id=to_char(revised_booking,'TM9') || '/2' and column_name='ROOM_TYPE_ID'
      and staff_id=1 and old_value is not null and new_value is null;
    check_case(found,1,'O19 Passenger removal audit');

    select count(*) into found from insurance_family_member f join insurance i on i.insurance_id=f.insurance_id
      where i.booking_id=finance_booking and i.customer_id=customer_key and i.insurance_verified='Y'
        and f.member_name='Fictional Covered Relative' and f.relationship='Child'
        and exists (select 1 from audit_log a where a.table_name='INSURANCE_FAMILY_MEMBER' and a.staff_id=2
                      and a.record_id=to_char(f.family_member_id,'TM9') and a.column_name='INSURANCE_ID'
                      and dbms_lob.substr(a.new_value,30,1)=to_char(i.insurance_id,'TM9'));
    check_case(found,1,'O20 Family member attached to the exact passenger insurance with actor audit');

    select count(*) into found from audit_log
      where table_name='STAFF' and record_id='2' and column_name='STAFF_NAME' and staff_id=4
        and (dbms_lob.substr(old_value,120,1) like '% QA' or dbms_lob.substr(new_value,120,1) like '% QA');
    if found < 2 then raise_application_error(-20341,'Missing Manager staff update and restoration audit'); end if;
    dbms_output.put_line('PASS O21 Staff directory edits attributed to Management');
end;
/
exit success rollback
