prompt Phase 2 default group thresholds

savepoint before_phase2_thresholds;

declare
    departure_key number;
    booking_key number;
    payment_key number;
    one_customer number;
    customer_ids sys.odcinumberlist := sys.odcinumberlist();
    late_customers sys.odcinumberlist := sys.odcinumberlist();
    code_value number := 0;
    a number;
    b number;
    status_value varchar2(20);
    flag varchar2(1);

    procedure verify(p_ok boolean, p_case varchar2) is
    begin
        if p_ok then
            dbms_output.put_line('PASS ' || p_case);
        else
            raise_application_error(-20290, 'Failed ' || p_case);
        end if;
    end;
begin
    insert into departure (package_id,departure_date,return_date,package_price,maximum_capacity)
    values (1,date '2031-10-10',date '2031-10-12',700,24) returning departure_id into departure_key;
    for i in 1 .. 16 loop
        bh_operations.find_or_register_customer(1,'Fictional threshold guest','P2-SIZE-' || to_char(i,'TM9'),
                                                date '2036-01-01',one_customer);
        if i <= 9 then
            customer_ids.extend;
            customer_ids(i) := one_customer;
        elsif i > 10 then
            late_customers.extend;
            late_customers(i-10) := one_customer;
        end if;
        if i = 10 then
            bh_operations.create_booking(1,one_customer,departure_key,date '2031-09-01',
                sys.odcinumberlist(one_customer),sys.odcinumberlist(1),booking_key);
        end if;
    end loop;

    bh_operations.create_booking(1,customer_ids(1),departure_key,date '2031-09-01',customer_ids,
        sys.odcinumberlist(1,1,1,1,1,1,1,1,1),one_customer,
        p_deposit_amount=>100,p_deposit_receipt=>'P2-SIZE-NINE');
    begin
        bh_operations.confirm_departure(2,departure_key);
    exception
        when others then
            code_value := sqlcode;
            if code_value <> -20115 then raise; end if;
    end;
    select confirmed_passengers,group_minimum_met,departure_status into a,flag,status_value
      from bh_departure_occupancy where departure_id=departure_key;
    verify(code_value=-20115 and a=9 and flag='N' and status_value='OPEN','P19 default group rejects confirmation at nine');
    bh_operations.record_payment(3,booking_key,date '2031-09-02','DEPOSIT',100,'CASH','P2-SIZE-TEN',payment_key);
    bh_operations.confirm_departure(2,departure_key);
    select confirmed_passengers,departure_status into a,status_value
      from bh_departure_occupancy where departure_id=departure_key;
    verify(a=10 and status_value='CONFIRMED','P19 default group confirms at ten');

    bh_operations.create_booking(1,late_customers(1),departure_key,date '2031-09-03',
        sys.odcinumberlist(late_customers(1),late_customers(2),late_customers(3),late_customers(4),late_customers(5)),
        sys.odcinumberlist(1,1,1,1,1),booking_key,p_deposit_amount=>100,p_deposit_receipt=>'P2-SIZE-FIFTEEN');
    select confirmed_passengers,leader_required into a,flag
      from bh_departure_occupancy where departure_id=departure_key;
    verify(a=15 and flag='N','P19 fifteen confirmed passengers are allowed without a leader');
    bh_operations.create_booking(1,late_customers(6),departure_key,date '2031-09-03',
        sys.odcinumberlist(late_customers(6)),sys.odcinumberlist(1),booking_key);
    begin
        bh_operations.record_payment(3,booking_key,date '2031-09-03','DEPOSIT',100,'CASH','P2-SIZE-SIXTEEN',payment_key);
        code_value := 0;
    exception
        when others then
            code_value := sqlcode;
            if code_value <> -20115 then raise; end if;
    end;
    select confirmed_paid,booking_status into b,status_value from bh_booking_balances where booking_id=booking_key;
    verify(code_value=-20115 and b=0 and status_value='PENDING',
           'P19 sixteenth passenger requires a leader before the deposit confirms');
    bh_operations.confirm_departure(2,departure_key,2);
    bh_operations.record_payment(3,booking_key,date '2031-09-03','DEPOSIT',100,'CASH','P2-SIZE-SIXTEEN',payment_key);
    select confirmed_passengers,leader_required,tour_leader_id into a,flag,b
      from bh_departure_occupancy where departure_id=departure_key;
    verify(a=16 and flag='Y' and b=2,'P19 assigning a leader permits the sixteenth confirmed passenger');
end;
/

rollback to before_phase2_thresholds;
