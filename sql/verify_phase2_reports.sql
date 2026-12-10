prompt Phase 2 report assertions against the original seed

declare
    a number;
    b number;
    c number;
    d number;
    e number;

    procedure verify(p_ok boolean, p_case varchar2) is
    begin
        if p_ok then
            dbms_output.put_line('PASS ' || p_case);
        else
            raise_application_error(-20290, 'Failed ' || p_case);
        end if;
    end;
begin
    select reserved_seats,confirmed_passengers,remaining_seats into a,b,c
      from bh_departure_occupancy where departure_id=1;
    verify(a=10 and b=10 and c=14,'P16 JOIN and COUNT exclude cancelled seats and count passengers, not bookings');
    select reserved_seats,confirmed_passengers,remaining_seats into a,b,c
      from bh_departure_occupancy where departure_id=2;
    verify(a=1 and b=0 and c=21,'P16 provisional reservation is held but is not a confirmed passenger');

    select count(*),min(bb.booking_id),sum(bb.passenger_count),sum(bb.confirmed_paid),sum(bb.outstanding_balance)
      into a,b,c,d,e
      from bh_booking_balances bb
     where bb.outstanding_balance > 0
       and exists (
           select 1 from payment p where p.booking_id = bb.booking_id
            and p.payment_type = 'DEPOSIT' and p.payment_status = 'CONFIRMED'
       );
    verify(a=1 and b=101 and c=2 and d=1200 and e=2100,
           'P17 SUM and nested EXISTS return booking 101 once, paid 1200 and outstanding 2100');

    select cancellation_charge,refundable_amount,refund_amount,remaining_refundable_amount
      into a,b,c,d from bh_cancellation_summary where booking_id=102;
    verify(a=120 and b=480 and c=480 and d=0,'P18 cancellation/refund JOIN returns the seed assessment and actual payment');
    select count(*) into a from bh_invoice_details;
    select count(*) into b from bh_invoice_details i join flight f on f.departure_id=i.departure_id;
    select count(*) into c from bh_invoice_details i join payment p on p.booking_id=i.booking_id
     where p.payment_status='CONFIRMED';
    verify(a=3 and b=6 and c=5,'P18 three invoice headers, six flight lines and five confirmed receipt lines stay separate');
end;
/
