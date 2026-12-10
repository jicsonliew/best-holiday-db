-- Owner-only. Commits a separate fictional departure for one browser test run.
whenever oserror exit failure rollback
whenever sqlerror exit failure rollback
set define off
set echo off
set serveroutput on
@@require_owner.sql

declare
    package_key number;
    departure_key number;
begin
    insert into tour_package(package_name,destination,itinerary,hotel_name,meals_included)
    values ('Cloud Coast Weekend · Browser demo','Fictional Cloud Coast',
            'Two days of fictional staff training travel.','Example Harbour Hotel','Breakfast and dinner')
    returning package_id into package_key;
    insert into departure (package_id, departure_date, return_date, package_price, maximum_capacity,
                           minimum_group_size, tour_leader_min_size)
    values (package_key, date '2031-11-18', date '2031-11-20', 1000, 2, 2, 2)
    returning departure_id into departure_key;
    insert into flight(departure_id,flight_leg,flight_no,depart_datetime,arrive_datetime)
    values(departure_key,'OUTBOUND','BH801',timestamp '2031-11-18 07:30:00 +08:00',
           timestamp '2031-11-18 10:30:00 +08:00');
    insert into flight(departure_id,flight_leg,flight_no,depart_datetime,arrive_datetime)
    values(departure_key,'RETURN','BH802',timestamp '2031-11-20 17:00:00 +08:00',
           timestamp '2031-11-20 20:00:00 +08:00');
    commit;
    dbms_output.put_line('PHASE3_FIXTURE_ID=' || departure_key);
end;
/
exit success rollback
