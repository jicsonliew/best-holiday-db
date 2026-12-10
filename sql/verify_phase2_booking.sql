prompt Phase 2 booking, capacity and first payment

savepoint before_phase2_booking;

declare
    departure_key number;
    customer_key number;
    existing_key number;
    booking_key number;
    payment_key number;
    booking_count number;
    passenger_count number;
    payment_count number;
    audit_count number;
    found number;
    booking_status_value booking.booking_status%type;
    customer_search sys_refcursor;
    searched_customer customer%rowtype;

    procedure verify(p_ok boolean, p_case varchar2) is
    begin
        if p_ok then
            dbms_output.put_line('PASS ' || p_case);
        else
            raise_application_error(-20290, 'Failed ' || p_case);
        end if;
    end;

    procedure expect_unchanged(p_statement varchar2, p_code number, p_case varchar2) is
        result_code number := 0;
        bookings_before number;
        passengers_before number;
        payments_before number;
        audits_before number;
    begin
        select count(*) into bookings_before from booking;
        select count(*) into passengers_before from booking_passenger;
        select count(*) into payments_before from payment;
        select count(*) into audits_before from audit_log;
        begin
            execute immediate p_statement using departure_key;
        exception
            when others then
                result_code := sqlcode;
                if result_code <> p_code then raise; end if;
        end;
        select count(*) into booking_count from booking;
        select count(*) into passenger_count from booking_passenger;
        select count(*) into payment_count from payment;
        select count(*) into audit_count from audit_log;
        verify(result_code = p_code and bookings_before = booking_count
               and passengers_before = passenger_count and payments_before = payment_count
               and audits_before = audit_count, p_case || ' (' || p_code || ') left no partial rows');
    end;
begin
    insert into departure (package_id, departure_date, return_date, package_price, maximum_capacity,
                           minimum_group_size, tour_leader_min_size)
    values (1, date '2031-07-10', date '2031-07-13', 900, 2, 1, 2)
    returning departure_id into departure_key;

    bh_operations.find_or_register_customer(1,'Phase Two Fictional Guest',' P2-SALES-PASSPORT ',
                                            date '2034-01-01',customer_key,'P2-SALES-IC');
    bh_operations.find_or_register_customer(1,'Phase Two Fictional Guest','p2-sales-passport',
                                            date '2034-01-01',existing_key,'p2-sales-ic');
    select count(*) into found from customer where passport_number = 'P2-SALES-PASSPORT';
    verify(customer_key = existing_key and found = 1, 'P01 register and reuse a normalized identity');
    bh_operations.find_customers(1,'fictional guest',customer_search);
    fetch customer_search into searched_customer.customer_id, searched_customer.customer_name,
        searched_customer.ic_number, searched_customer.passport_number,
        searched_customer.passport_expiry_date, searched_customer.phone_number;
    verify(customer_search%found and searched_customer.customer_id = customer_key,
           'P01 search returns the registered customer');
    close customer_search;

    expect_unchanged(q'~
        declare id number;
        begin
            bh_operations.create_booking(1,1,:departure_id,date '2031-06-01',
                sys.odcinumberlist(1,1),sys.odcinumberlist(1,1),id);
        end;~', -20106, 'P02 duplicate second passenger');
    expect_unchanged(q'~
        declare id number;
        begin
            bh_operations.create_booking(1,1,:departure_id,date '2031-06-01',
                sys.odcinumberlist(),sys.odcinumberlist(),id);
        end;~', -20105, 'P02 empty booking');
    expect_unchanged(q'~
        declare id number;
        begin
            bh_operations.create_booking(1,1,:departure_id,date '2031-06-01',
                sys.odcinumberlist(1),sys.odcinumberlist(1),id,
                p_deposit_amount => 50,p_deposit_receipt => 'P2-BAD-CARD',p_deposit_method => 'CREDIT_CARD');
        end;~', -20104, 'P02 rejected deposit rolled back the new booking and its audit');
    expect_unchanged(q'~
        declare id number;
        begin
            bh_operations.create_booking(1,1,:departure_id,date '2031-06-01',
                sys.odcinumberlist(1),sys.odcinumberlist(1),id,
                p_deposit_amount => 50,p_deposit_receipt => 'DEMO-REC-001');
        end;~', -1, 'P02 duplicate receipt rolled back the combined operation');

    savepoint before_combined_booking;
    bh_operations.create_booking(1,1,departure_key,date '2031-06-01',sys.odcinumberlist(1),
                                  sys.odcinumberlist(1),booking_key,p_deposit_amount => 50,
                                  p_deposit_receipt => 'P2-COMBINED');
    select count(*) into found from booking b join payment p on p.booking_id = b.booking_id
     where b.booking_id = booking_key and b.booking_status = 'CONFIRMED'
       and p.payment_type = 'DEPOSIT' and p.payment_status = 'CONFIRMED' and p.payment_amount = 50;
    verify(found = 1, 'P03 atomic booking with a confirmed deposit');
    rollback to before_combined_booking;

    bh_operations.create_booking(1,1,departure_key,date '2031-06-01',
                                  sys.odcinumberlist(1),sys.odcinumberlist(1),booking_key);
    expect_unchanged(q'~
        declare id number;
        begin
            bh_operations.create_booking(1,1,:departure_id,date '2031-06-01',
                sys.odcinumberlist(2,3),sys.odcinumberlist(1,1),id);
        end;~', -20107, 'P04 a pending booking holds a seat and a failed party creates no rows');

    bh_operations.add_passenger(1,booking_key,customer_key,4);
    bh_operations.record_payment(1,booking_key,date '2031-06-01','DEPOSIT',250,'CASH','P2-BOOK-DEPOSIT',payment_key);
    select booking_status into booking_status_value from booking where booking_id = booking_key;
    select count(*) into found from payment where payment_id = payment_key and payment_amount = 250;
    verify(booking_status_value = 'CONFIRMED' and found = 1,
           'P05 booking, second passenger and deposit completed');
    select sum(price_at_booking) into found from booking_passenger where booking_id = booking_key;
    verify(found = 1900, 'P05 agreed passenger prices include the single-room surcharge');
    select count(*) into found from audit_log
     where table_name = 'BOOKING' and record_id = to_char(booking_key,'TM9') and staff_id = 1
       and column_name = 'BOOKING_STATUS' and action_type in ('INSERT','UPDATE');
    verify(found = 2, 'P05 staff-attributed booking and deposit status audit');
end;
/

rollback to before_phase2_booking;
