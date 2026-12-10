savepoint before_probes;

declare
    n                 number;
    second_value      number;
    third_value       number;
    flag              varchar2(1);

    procedure require_true(condition boolean, test_case varchar2) is
    begin
        if condition then
            dbms_output.put_line('PASS ' || test_case);
        else
            raise_application_error(-20032, 'Failed ' || test_case);
        end if;
    end;

    procedure expect_rejection(
        statement_text varchar2, expected_code number, expected_detail varchar2, test_case varchar2
    ) is
        actual_code number;
        actual_detail varchar2(4000);
    begin
        begin
            execute immediate statement_text;
        exception
            when others then
                actual_code := sqlcode;
                actual_detail := sqlerrm;
        end;

        if actual_code = expected_code and instr(upper(actual_detail), upper(expected_detail)) > 0 then
            dbms_output.put_line('PASS ' || test_case || ' (' || actual_code || ')');
        else
            raise_application_error(-20033, 'Failed ' || test_case || ': ' ||
                nvl(substr(actual_detail, 1, 700), 'The statement unexpectedly succeeded.'));
        end if;
    end;
begin
    select count(*) into n
      from booking b
     where not exists (select 1 from booking_passenger p where p.booking_id = b.booking_id);
    require_true(n = 0, 'S03 every seeded booking has at least one passenger');

    select count(*) into n from booking_passenger where booking_id = 101;
    require_true(n = 2, 'S03 one booking accepts two distinct passenger keys');
    expect_rejection(
        'insert into booking_passenger values (101, 1, 1, 1600)',
        -1, 'PK_BOOKING_PASSENGER', 'S03 duplicate booking passenger'
    );

    select count(*) into n from booking where booking_id = 101 and agent_id is null;
    select count(*) into second_value from departure where departure_id = 2 and tour_leader_id is null;
    require_true(n = 1 and second_value = 1, 'S04 agent and tour leader are optional');
    expect_rejection(
        q'~insert into booking (booking_id, customer_id, departure_id, staff_id, booking_date)
           values (901, 1, 1, null, date '2030-01-16')~',
        -1400, 'STAFF_ID', 'S04 mandatory handling staff'
    );
    expect_rejection(
        q'~insert into booking (booking_id, customer_id, departure_id, staff_id, booking_date)
           values (901, 1, 1, 999, date '2030-01-16')~',
        -2291, 'FK_BOOKING_STAFF', 'S04 unknown handling staff'
    );

    select insurance_verified into flag from insurance where insurance_id = 2;
    require_true(flag = 'N', 'S05 insurance defaults to unverified');
    expect_rejection(
        q'~insert into insurance (insurance_id, booking_id, customer_id, policy_no)
           values (901, 101, 3, 'TEST-POL-901')~',
        -2291, 'FK_INSURANCE_PASSENGER', 'S05 existing booking and customer with no matching passenger pair'
    );
    expect_rejection(
        q'~insert into insurance (insurance_id, booking_id, customer_id, policy_no)
           values (901, 101, 1, 'TEST-POL-901')~',
        -1, 'UQ_INSURANCE_PASSENGER', 'S05 one policy per passenger pair'
    );
    expect_rejection(
        q'~insert into insurance (insurance_id, booking_id, customer_id, policy_no)
           values (901, null, 1, 'TEST-POL-901')~',
        -1400, 'BOOKING_ID', 'S05 mandatory insurance booking key'
    );
    expect_rejection(
        q'~insert into insurance (insurance_id, booking_id, customer_id, policy_no)
           values (901, 101, null, 'TEST-POL-901')~',
        -1400, 'CUSTOMER_ID', 'S05 mandatory insurance customer key'
    );

    expect_rejection(
        q'~insert into invoice values ('TEST-INV-901', 101, date '2030-02-01', 'DEMO-V1', 500)~',
        -1, 'UQ_INVOICE_BOOKING', 'S06 one invoice per booking'
    );
    expect_rejection(
        q'~insert into instalment_plan values (901, 101, 4, date '2030-01-15', date '2030-02-15', 1, 100)~',
        -1, 'UQ_INSTALMENT_PLAN_BOOKING', 'S06 one instalment plan per booking'
    );
    expect_rejection(
        q'~insert into cancellation values (901, 102, 3, date '2030-03-22', 'Duplicate', 120, 480)~',
        -1, 'UQ_CANCELLATION_BOOKING', 'S06 one cancellation per booking'
    );
    expect_rejection(
        q'~insert into refund values (901, 1, date '2030-03-25', 20, 'TEST-REF-901')~',
        -1, 'UQ_REFUND_CANCELLATION', 'S06 one refund per cancellation'
    );

    expect_rejection(
        q'~insert into payment (
               payment_id, booking_id, payment_date, payment_type, payment_amount, payment_method
           ) values (901, 101, date '2030-01-16', 'DEPOSIT', 50, 'CREDIT_CARD')~',
        -2290, 'CK_PAYMENT_CARD_FAIR', 'S07 credit card excluded outside a fair'
    );
    select count(*) into n from payment
     where payment_method = 'CREDIT_CARD' and payment_context = 'TRAVEL_FAIR' and payment_status = 'CONFIRMED';
    require_true(n = 1, 'S07 seeded fair credit-card payment accepted');

    expect_rejection(
        q'~insert into flight values (
               901, 1, 'OUTBOUND', 'ZZ901',
               timestamp '2030-04-10 09:00:00 +08:00',
               timestamp '2030-04-10 10:00:00 +10:00'
           )~',
        -2290, 'CK_FLIGHT_TIMES', 'S08 flight arrival earlier in UTC rejected'
    );
    insert into flight values (
        901, 1, 'OUTBOUND', 'ZZ901',
        timestamp '2030-04-10 09:00:00 +08:00',
        timestamp '2030-04-10 08:30:00 +06:00'
    );
    require_true(sql%rowcount = 1, 'S08 flight arrival later in UTC accepted');
    rollback to before_probes;

    select count(*) into n from booking b join booking_passenger p on p.booking_id = b.booking_id
     where b.departure_id = 1 and b.booking_status = 'CONFIRMED';
    require_true(n = 10, 'S09 confirmed departure fixture has ten active passengers');

    select sum(payment_amount) into n from payment
     where booking_id = 101 and payment_status = 'CONFIRMED';
    select invoice_total into second_value from invoice where booking_id = 101;
    require_true(n = 1200 and second_value = 3300 and second_value - n = 2100,
                 'S09 booking 101 confirmed paid 1200 and outstanding 2100');

    update booking_passenger set price_at_booking = 1800 where booking_id = 101 and customer_id = 2;
    select sum(price_at_booking) into n from booking_passenger where booking_id = 101;
    select invoice_total into second_value from invoice where booking_id = 101;
    require_true(n = 3400 and second_value = 3300, 'S10 repricing preserves issued total');
    expect_rejection(
        'update invoice set invoice_total = 3400 where booking_id = 101',
        -20010, 'issued invoice total', 'S10 direct total edit rejected'
    );

    select c.cancellation_charge, c.refundable_amount, r.refund_amount
      into n, second_value, third_value
      from cancellation c join refund r on r.cancellation_id = c.cancellation_id
     where c.booking_id = 102;
    require_true(n = 120 and second_value = 480 and third_value = 480,
                 'S11 assessed charge, refundable balance and disbursement stored separately');

    update payment set payment_amount = 700 where payment_id = 3;
    select c.cancellation_charge, c.refundable_amount, r.refund_amount
      into n, second_value, third_value
      from cancellation c join refund r on r.cancellation_id = c.cancellation_id
     where c.booking_id = 102;
    require_true(n = 120 and second_value = 480 and third_value = 480,
                 'S11 editing a payment does not recalculate historical amounts');

    expect_rejection(
        'update audit_log set record_id = ''changed'' where audit_id = 1',
        -20011, 'append-only', 'S12 audit update rejected'
    );
    expect_rejection(
        'delete from audit_log where audit_id = 1',
        -20011, 'append-only', 'S12 audit delete rejected'
    );
    expect_rejection(
        q'~insert into audit_log (audit_id, staff_id, table_name, record_id, column_name, action_type, old_value)
           values (901, 1, 'BOOKING', '101', 'STATUS', 'INSERT', 'UNEXPECTED')~',
        -20012, 'absent side', 'S12 insert audit has no old value'
    );
end;
/

rollback to before_probes;

column departure_status format a18
column invoice_no format a18
column refund_letter_no format a18

prompt Seed departure summary
select d.departure_id, d.departure_status, count(p.customer_id) as confirmed_passengers,
       d.maximum_capacity - count(p.customer_id) as remaining_places
  from departure d
  left join booking b on b.departure_id = d.departure_id and b.booking_status = 'CONFIRMED'
  left join booking_passenger p on p.booking_id = b.booking_id
 group by d.departure_id, d.departure_status, d.maximum_capacity
 order by d.departure_id;

prompt Seed invoices and confirmed receipts
select i.invoice_no, i.invoice_total,
       nvl(p.paid, 0) as confirmed_paid,
       i.invoice_total - nvl(p.paid, 0) as gross_balance
  from invoice i
  left join (
      select booking_id, sum(payment_amount) as paid
        from payment
       where payment_status = 'CONFIRMED'
       group by booking_id
  ) p on p.booking_id = i.booking_id
  join booking b on b.booking_id = i.booking_id
 where b.booking_status = 'CONFIRMED'
 order by i.invoice_no;

prompt Seed cancellation and refund amounts
select c.booking_id, c.cancellation_charge, c.refundable_amount,
       r.refund_amount, r.refund_letter_no
  from cancellation c
  left join refund r on r.cancellation_id = c.cancellation_id
 order by c.booking_id;
