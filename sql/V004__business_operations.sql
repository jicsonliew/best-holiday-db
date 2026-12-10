prompt V004 Create the Phase 2 operations package

create or replace package bh_operations authid definer as
    procedure find_customers(p_staff number, p_search varchar2, p_results out sys_refcursor);
    procedure find_or_register_customer(
        p_staff number, p_name varchar2, p_passport varchar2, p_expiry date,
        p_customer_id out number, p_ic varchar2 default null, p_phone varchar2 default null
    );
    procedure create_booking(
        p_staff number, p_lead_customer number, p_departure number, p_booked_on date,
        p_passengers sys.odcinumberlist, p_rooms sys.odcinumberlist, p_booking_id out number,
        p_agent number default null, p_deposit_amount number default null,
        p_deposit_receipt varchar2 default null, p_deposit_method varchar2 default 'BANK_TRANSFER',
        p_deposit_context varchar2 default 'STANDARD'
    );
    procedure add_passenger(p_staff number, p_booking number, p_customer number, p_room number);
    procedure record_payment(
        p_staff number, p_booking number, p_paid_on date, p_type varchar2, p_amount number,
        p_method varchar2, p_receipt varchar2, p_payment_id out number,
        p_context varchar2 default 'STANDARD', p_status varchar2 default 'CONFIRMED'
    );
    procedure resolve_payment(p_staff number, p_payment number, p_status varchar2, p_receipt varchar2 default null);
    procedure confirm_departure(p_staff number, p_departure number, p_leader number default null);
    procedure set_departure_price(p_staff number, p_departure number, p_price number);
    procedure approve_instalment_plan(
        p_staff number, p_booking number, p_approved_on date, p_first_due date,
        p_count number, p_amount number, p_plan_id out number
    );
    procedure issue_invoice(p_staff number, p_booking number, p_invoice_no varchar2, p_issued_on date, p_terms varchar2);
    procedure add_insurance(p_staff number, p_booking number, p_customer number, p_policy_no varchar2, p_insurance_id out number);
    procedure verify_insurance(p_staff number, p_booking number, p_customer number);
    procedure cancel_booking(p_staff number, p_booking number, p_cancelled_on date, p_reason varchar2, p_cancellation_id out number);
    procedure record_refund(p_staff number, p_cancellation number, p_refunded_on date, p_amount number,
                            p_letter_no varchar2, p_refund_id out number);
end bh_operations;
/

create or replace package body bh_operations as
    procedure require_rule(p_condition boolean, p_code pls_integer, p_message varchar2) is
    begin
        if p_condition then
            return;
        end if;
        raise_application_error(p_code, p_message);
    end;

    procedure require_role(p_staff number, p_roles varchar2) is
        staff_role_code staff_role.access_level%type;
    begin
        select r.access_level into staff_role_code
          from staff s join staff_role r on r.role_id = s.role_id
         where s.staff_id = p_staff;
        require_rule(instr('|' || p_roles || '|', '|' || staff_role_code || '|') > 0,
                     -20101, 'This staff role cannot perform the operation.');
    exception
        when no_data_found then
            raise_application_error(-20101, 'Unknown staff actor.');
    end;

    function number_text(p_value number) return varchar2 is
    begin
        return to_char(p_value, 'TM9', 'NLS_NUMERIC_CHARACTERS=''.,''');
    end;

    procedure write_audit(
        p_staff number, p_table varchar2, p_key varchar2, p_column varchar2,
        p_action varchar2, p_old varchar2, p_new varchar2
    ) is
    begin
        insert into audit_log (staff_id, table_name, record_id, column_name, action_type, old_value, new_value)
        values (p_staff, p_table, p_key, p_column, p_action, p_old, p_new);
    end;

    procedure lock_departure(p_id number, p_departure out departure%rowtype) is
        locked_id number;
    begin
        select departure_id into locked_id from departure where departure_id = p_id for update;
        -- Read the current values after a session waiting on the lock has resumed.
        select * into p_departure from departure where departure_id = locked_id;
    exception
        when no_data_found then
            raise_application_error(-20102, 'Departure does not exist.');
    end;

    procedure lock_booking(p_id number, p_booking out booking%rowtype, p_departure out departure%rowtype) is
        departure_key number;
    begin
        select departure_id into departure_key from booking where booking_id = p_id;
        -- All booking-related operations take the departure lock before any booking lock.
        lock_departure(departure_key, p_departure);
        select * into p_booking from booking where booking_id = p_id for update;
    exception
        when no_data_found then
            raise_application_error(-20102, 'Booking does not exist.');
    end;

    procedure require_active(p_booking booking%rowtype, p_departure departure%rowtype) is
    begin
        require_rule(p_booking.booking_status in ('PENDING','CONFIRMED')
                     and p_departure.departure_status in ('OPEN','CONFIRMED'),
                     -20103, 'Booking and departure must be active.');
    end;

    procedure require_money(p_amount number, p_allow_zero boolean default false) is
    begin
        require_rule((p_amount > 0 or (p_allow_zero and p_amount = 0))
                     and p_amount = round(p_amount, 2) and p_amount <= 9999999999.99,
                     -20104, 'Specify a valid MYR amount with at most two decimal places.');
    end;

    function seat_count(p_departure number, p_confirmed_only boolean default false) return number is
        occupied number;
        pending_status booking.booking_status%type;
    begin
        if not p_confirmed_only then
            pending_status := 'PENDING';
        end if;
        select count(*) into occupied from booking b
          join booking_passenger bp on bp.booking_id = b.booking_id
         where b.departure_id = p_departure
           and (b.booking_status = 'CONFIRMED' or b.booking_status = pending_status);
        return occupied;
    end;

    procedure require_leader(p_departure departure%rowtype, p_new_confirmed number) is
    begin
        if p_departure.departure_status = 'CONFIRMED' and p_departure.tour_leader_id is null then
            require_rule(seat_count(p_departure.departure_id, true) + p_new_confirmed <
                         p_departure.tour_leader_min_size,
                         -20115, 'Assign a tour leader before reaching the confirmed passenger threshold.');
        end if;
    end;

    procedure require_passport(p_customer number, p_return_date date) is
        expiry customer.passport_expiry_date%type;
    begin
        select passport_expiry_date into expiry from customer where customer_id = p_customer for update;
        require_rule(trunc(expiry) >= trunc(p_return_date), -20105, 'Passport must cover the trip return date.');
    exception
        when no_data_found then
            raise_application_error(-20105, 'Customer record is required.');
    end;

    function amount_paid(p_booking number) return number is
        paid number;
    begin
        select nvl(sum(payment_amount),0) into paid from payment
         where booking_id = p_booking and payment_status = 'CONFIRMED';
        return paid;
    end;

    function booked_total(p_booking number) return number is
        total number;
    begin
        select nvl(sum(price_at_booking),0) into total from booking_passenger where booking_id = p_booking;
        return total;
    end;

    function sale_total(p_booking number) return number is
        total invoice.invoice_total%type;
    begin
        select invoice_total into total from invoice where booking_id = p_booking;
        return total;
    exception
        when no_data_found then
            return booked_total(p_booking);
    end;

    procedure find_customers(p_staff number, p_search varchar2, p_results out sys_refcursor) is
        term varchar2(4000) := upper(trim(p_search));
    begin
        require_role(p_staff, 'SALES|MANAGER');
        require_rule(term is not null, -20105, 'Specify a customer name or identifier.');
        open p_results for
            select customer_id, customer_name, ic_number, passport_number, passport_expiry_date, phone_number
              from customer
             where to_char(customer_id,'TM9') = term or upper(ic_number) = term
                or upper(passport_number) = term or instr(upper(customer_name),term) > 0
             order by customer_name, customer_id;
    end;

    function match_customer(p_passport varchar2, p_ic varchar2) return number is
        hits number;
        candidate number;
        existing_passport customer.passport_number%type;
        existing_ic customer.ic_number%type;
    begin
        select count(*), min(customer_id) into hits, candidate from customer
         where upper(passport_number) = p_passport or upper(ic_number) = p_ic;
        require_rule(hits <= 1, -20105, 'Customer identifiers match different records.');
        if hits = 1 then
            select upper(passport_number), upper(ic_number) into existing_passport, existing_ic
              from customer where customer_id = candidate;
            require_rule(existing_passport = p_passport
                         and (p_ic is null or existing_ic is null or existing_ic = p_ic),
                         -20105, 'Review conflicting identifiers or a passport renewal before booking.');
        end if;
        return candidate;
    end;

    procedure find_or_register_customer(
        p_staff number, p_name varchar2, p_passport varchar2, p_expiry date,
        p_customer_id out number, p_ic varchar2 default null, p_phone varchar2 default null
    ) is
        passport_key varchar2(4000) := upper(trim(p_passport));
        ic_key varchar2(4000) := upper(trim(p_ic));
    begin
        savepoint bh_operation;
        require_role(p_staff, 'SALES|MANAGER');
        require_rule(passport_key is not null and length(passport_key) <= 30
                     and (ic_key is null or length(ic_key) <= 30),
                     -20105, 'Provide valid customer identifiers.');
        p_customer_id := match_customer(passport_key, ic_key);
        if p_customer_id is null then
            require_rule(trim(p_name) is not null and p_expiry is not null,
                         -20105, 'A new customer needs a name and passport expiry.');
            begin
                insert into customer (customer_name, passport_number, passport_expiry_date, ic_number, phone_number)
                values (trim(p_name), passport_key, trunc(p_expiry), ic_key, trim(p_phone))
                returning customer_id into p_customer_id;
            exception
                when dup_val_on_index then
                    -- A concurrent registration may have committed the same identity.
                    p_customer_id := match_customer(passport_key, ic_key);
                    if p_customer_id is null then
                        raise;
                    end if;
                    return;
            end;
            write_audit(p_staff,'CUSTOMER',number_text(p_customer_id),'CUSTOMER_ID',
                        'INSERT',null,number_text(p_customer_id));
        end if;
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure insert_passenger(
        p_staff number, p_booking number, p_customer number, p_room number, p_departure departure%rowtype
    ) is
        surcharge room_type.extra_charge%type;
        agreed_price booking_passenger.price_at_booking%type;
        existing_count number;
        record_key audit_log.record_id%type;
    begin
        select count(*) into existing_count from booking_passenger
         where booking_id = p_booking and customer_id = p_customer;
        require_rule(existing_count = 0, -20106, 'This customer is already a passenger on the booking.');
        require_rule(seat_count(p_departure.departure_id) < p_departure.maximum_capacity,
                     -20107, 'Departure capacity would be exceeded.');
        require_passport(p_customer, p_departure.return_date);
        select extra_charge into surcharge from room_type where room_type_id = p_room;
        agreed_price := p_departure.package_price + surcharge;
        insert into booking_passenger (booking_id, customer_id, room_type_id, price_at_booking)
        values (p_booking, p_customer, p_room, agreed_price);
        record_key := number_text(p_booking) || '/' || number_text(p_customer);
        write_audit(p_staff,'BOOKING_PASSENGER',record_key,'ROOM_TYPE_ID','INSERT',null,number_text(p_room));
        write_audit(p_staff,'BOOKING_PASSENGER',record_key,'PRICE_AT_BOOKING','INSERT',null,number_text(agreed_price));
    exception
        when no_data_found then
            raise_application_error(-20102, 'Room type does not exist.');
    end;

    procedure require_payment_type(
        p_booking booking%rowtype, p_departure departure%rowtype, p_type varchar2, p_amount number,
        p_confirming boolean
    ) is
        plan instalment_plan%rowtype;
        instalments_paid number;
        instalment_count number;
    begin
        require_rule(p_type in ('DEPOSIT','BALANCE','INSTALMENT'), -20104, 'Unknown payment type.');
        if p_type <> 'DEPOSIT' then
            require_rule(p_booking.booking_status = 'CONFIRMED', -20109, 'Confirm a deposit first.');
        end if;
        if p_type = 'BALANCE' then
            require_rule(p_departure.departure_status = 'CONFIRMED', -20109, 'Confirm the group before collecting a balance.');
        elsif p_type = 'INSTALMENT' then
            select * into plan from instalment_plan where booking_id = p_booking.booking_id;
            if p_confirming then
                select nvl(sum(payment_amount),0), count(*) into instalments_paid, instalment_count
                  from payment where booking_id = p_booking.booking_id
                   and payment_type = 'INSTALMENT' and payment_status = 'CONFIRMED';
                require_rule(instalments_paid + p_amount <= plan.agreed_plan_amount
                             and instalment_count < plan.number_of_instalments,
                             -20110, 'Confirmed instalments would exceed the approved plan.');
            end if;
        end if;
    exception
        when no_data_found then
            raise_application_error(-20110, 'An approved instalment plan is required.');
    end;

    procedure require_confirmation(
        p_booking booking%rowtype, p_departure departure%rowtype, p_type varchar2, p_amount number,
        p_receipt varchar2
    ) is
        passengers number;
    begin
        require_rule(trim(p_receipt) is not null, -20104, 'Confirmed payments need a receipt number.');
        require_rule(amount_paid(p_booking.booking_id) + p_amount <= sale_total(p_booking.booking_id),
                     -20111, 'Payment would exceed the booking total.');
        if p_type = 'DEPOSIT' and p_booking.booking_status = 'PENDING' then
            select count(*) into passengers from booking_passenger where booking_id = p_booking.booking_id;
            require_rule(passengers > 0, -20105, 'A booking needs at least one passenger.');
            require_leader(p_departure, passengers);
        end if;
    end;

    procedure apply_confirmed_deposit(p_staff number, p_booking booking%rowtype, p_type varchar2) is
    begin
        if p_type = 'DEPOSIT' and p_booking.booking_status = 'PENDING' then
            update booking set booking_status = 'CONFIRMED' where booking_id = p_booking.booking_id;
            write_audit(p_staff,'BOOKING',number_text(p_booking.booking_id),'BOOKING_STATUS',
                        'UPDATE','PENDING','CONFIRMED');
        end if;
    end;

    procedure post_payment(
        p_staff number, p_booking booking%rowtype, p_departure departure%rowtype, p_paid_on date,
        p_type varchar2, p_amount number, p_method varchar2, p_receipt varchar2,
        p_context varchar2, p_status varchar2, p_payment_id out number
    ) is
        payment_key audit_log.record_id%type;
    begin
        require_active(p_booking, p_departure);
        require_rule(trunc(p_paid_on) between trunc(p_booking.booking_date) and trunc(p_departure.departure_date),
                     -20104, 'Payment date must fall between booking and departure.');
        require_money(p_amount);
        require_rule(p_status in ('PENDING','CONFIRMED'), -20104, 'New payments must be pending or confirmed.');
        require_rule(p_method in ('BANK_TRANSFER','CHEQUE','CASH','CREDIT_CARD') and
                     p_context in ('STANDARD','TRAVEL_FAIR') and
                     (p_method <> 'CREDIT_CARD' or p_context = 'TRAVEL_FAIR'),
                     -20104, 'Invalid method or context. Credit cards require a travel fair.');
        require_payment_type(p_booking, p_departure, p_type, p_amount, p_status = 'CONFIRMED');
        if p_status = 'CONFIRMED' then
            require_confirmation(p_booking, p_departure, p_type, p_amount, p_receipt);
        end if;
        insert into payment (booking_id, payment_date, payment_type, payment_amount, payment_method,
                             receipt_number, payment_context, payment_status)
        values (p_booking.booking_id, p_paid_on, p_type, p_amount, p_method, trim(p_receipt), p_context, p_status)
        returning payment_id into p_payment_id;
        payment_key := number_text(p_payment_id);
        write_audit(p_staff,'PAYMENT',payment_key,'PAYMENT_AMOUNT','INSERT',null,number_text(p_amount));
        write_audit(p_staff,'PAYMENT',payment_key,'PAYMENT_STATUS','INSERT',null,p_status);
        if p_status = 'CONFIRMED' then
            apply_confirmed_deposit(p_staff, p_booking, p_type);
        end if;
    end;

    procedure create_booking(
        p_staff number, p_lead_customer number, p_departure number, p_booked_on date,
        p_passengers sys.odcinumberlist, p_rooms sys.odcinumberlist, p_booking_id out number,
        p_agent number default null, p_deposit_amount number default null,
        p_deposit_receipt varchar2 default null, p_deposit_method varchar2 default 'BANK_TRANSFER',
        p_deposit_context varchar2 default 'STANDARD'
    ) is
        departure_row departure%rowtype;
        booking_row booking%rowtype;
        payment_id_unused number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'SALES|MANAGER');
        require_rule(p_passengers is not null and p_rooms is not null and p_passengers.count > 0
                     and p_passengers.count = p_rooms.count,
                     -20105, 'Provide at least one passenger and a room for each passenger.');
        require_rule(p_deposit_amount is not null or p_deposit_receipt is null,
                     -20104, 'Supply the amount for an initial deposit receipt.');
        lock_departure(p_departure, departure_row);
        require_rule(departure_row.departure_status in ('OPEN','CONFIRMED')
                     and trunc(p_booked_on) <= trunc(departure_row.departure_date),
                     -20103, 'Departure must be open for this booking date.');
        -- Use a consistent lock order across departures with overlapping travellers.
        for traveller in (select customer_id from customer
                           where customer_id = p_lead_customer
                              or customer_id in (select column_value from table(p_passengers))
                           order by customer_id for update) loop
            null;
        end loop;
        require_passport(p_lead_customer, departure_row.return_date);
        insert into booking (customer_id, departure_id, staff_id, agent_id, booking_date, booking_status)
        values (p_lead_customer, p_departure, p_staff, p_agent, p_booked_on, 'PENDING')
        returning booking_id into p_booking_id;
        write_audit(p_staff,'BOOKING',number_text(p_booking_id),'BOOKING_STATUS','INSERT',null,'PENDING');
        for i in 1 .. p_passengers.count loop
            insert_passenger(p_staff, p_booking_id, p_passengers(i), p_rooms(i), departure_row);
        end loop;
        if p_deposit_amount is not null then
            select * into booking_row from booking where booking_id = p_booking_id;
            post_payment(p_staff, booking_row, departure_row, p_booked_on, 'DEPOSIT', p_deposit_amount,
                         p_deposit_method, p_deposit_receipt, p_deposit_context, 'CONFIRMED', payment_id_unused);
        end if;
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure add_passenger(p_staff number, p_booking number, p_customer number, p_room number) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        fixed_terms number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'SALES|MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        select (select count(*) from invoice where booking_id = p_booking)
               + (select count(*) from instalment_plan where booking_id = p_booking)
          into fixed_terms from dual;
        require_rule(fixed_terms = 0, -20108, 'Passenger changes are closed after invoicing or plan approval.');
        if booking_row.booking_status = 'CONFIRMED' then
            require_leader(departure_row, 1);
        end if;
        insert_passenger(p_staff, p_booking, p_customer, p_room, departure_row);
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure record_payment(
        p_staff number, p_booking number, p_paid_on date, p_type varchar2, p_amount number,
        p_method varchar2, p_receipt varchar2, p_payment_id out number,
        p_context varchar2 default 'STANDARD', p_status varchar2 default 'CONFIRMED'
    ) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
    begin
        savepoint bh_operation;
        if p_type = 'DEPOSIT' then
            require_role(p_staff, 'ACCOUNTS|MANAGER|SALES');
        else
            require_role(p_staff, 'ACCOUNTS|MANAGER');
        end if;
        lock_booking(p_booking, booking_row, departure_row);
        post_payment(p_staff, booking_row, departure_row, p_paid_on, p_type, p_amount, p_method,
                     p_receipt, p_context, p_status, p_payment_id);
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure resolve_payment(p_staff number, p_payment number, p_status varchar2, p_receipt varchar2 default null) is
        booking_key number;
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        payment_row payment%rowtype;
        receipt_number_value payment.receipt_number%type;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'ACCOUNTS|MANAGER');
        require_rule(p_status in ('CONFIRMED','FAILED','VOID'), -20104, 'Specify a final payment status.');
        select booking_id into booking_key from payment where payment_id = p_payment;
        lock_booking(booking_key, booking_row, departure_row);
        select * into payment_row from payment where payment_id = p_payment for update;
        require_rule(payment_row.payment_status = 'PENDING', -20109, 'Only a pending payment can be resolved.');
        receipt_number_value := payment_row.receipt_number;
        if p_status = 'CONFIRMED' then
            require_active(booking_row, departure_row);
            receipt_number_value := coalesce(trim(p_receipt), receipt_number_value);
            require_payment_type(booking_row, departure_row, payment_row.payment_type, payment_row.payment_amount, true);
            require_confirmation(booking_row, departure_row, payment_row.payment_type,
                                 payment_row.payment_amount, receipt_number_value);
        else
            require_rule(p_receipt is null, -20104, 'A failed or void payment cannot receive a new receipt.');
        end if;
        update payment set payment_status = p_status, receipt_number = receipt_number_value where payment_id = p_payment;
        write_audit(p_staff,'PAYMENT',number_text(p_payment),'PAYMENT_STATUS','UPDATE','PENDING',p_status);
        if receipt_number_value is not null and
           (payment_row.receipt_number is null or receipt_number_value <> payment_row.receipt_number) then
            write_audit(p_staff,'PAYMENT',number_text(p_payment),'RECEIPT_NUMBER','UPDATE',
                        payment_row.receipt_number,receipt_number_value);
        end if;
        if p_status = 'CONFIRMED' then
            apply_confirmed_deposit(p_staff, booking_row, payment_row.payment_type);
        end if;
    exception
        when no_data_found then
            rollback to bh_operation;
            raise_application_error(-20102,'Payment does not exist.');
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure confirm_departure(p_staff number, p_departure number, p_leader number default null) is
        departure_row departure%rowtype;
        passengers number;
        leader_key number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        lock_departure(p_departure, departure_row);
        require_rule(departure_row.departure_status in ('OPEN','CONFIRMED'), -20103, 'Departure is closed.');
        passengers := seat_count(p_departure, true);
        require_rule(passengers >= departure_row.minimum_group_size, -20115, 'Minimum confirmed group size has not been reached.');
        leader_key := coalesce(p_leader, departure_row.tour_leader_id);
        require_rule(passengers < departure_row.tour_leader_min_size or leader_key is not null,
                     -20115, 'This group needs an assigned tour leader.');
        update departure set departure_status = 'CONFIRMED', tour_leader_id = leader_key
         where departure_id = p_departure;
        if departure_row.departure_status <> 'CONFIRMED' then
            write_audit(p_staff,'DEPARTURE',number_text(p_departure),'DEPARTURE_STATUS','UPDATE',
                        departure_row.departure_status,'CONFIRMED');
        end if;
        if leader_key is not null and (departure_row.tour_leader_id is null or leader_key <> departure_row.tour_leader_id) then
            write_audit(p_staff,'DEPARTURE',number_text(p_departure),'TOUR_LEADER_ID','UPDATE',
                        number_text(departure_row.tour_leader_id),number_text(leader_key));
        end if;
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure set_departure_price(p_staff number, p_departure number, p_price number) is
        departure_row departure%rowtype;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'MANAGER');
        require_money(p_price);
        lock_departure(p_departure, departure_row);
        require_rule(departure_row.departure_status in ('OPEN','CONFIRMED'), -20103, 'Departure is closed.');
        if departure_row.package_price <> p_price then
            update departure set package_price = p_price where departure_id = p_departure;
            write_audit(p_staff,'DEPARTURE',number_text(p_departure),'PACKAGE_PRICE','UPDATE',
                        number_text(departure_row.package_price),number_text(p_price));
        end if;
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure approve_instalment_plan(
        p_staff number, p_booking number, p_approved_on date, p_first_due date,
        p_count number, p_amount number, p_plan_id out number
    ) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        plan_count number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        require_money(p_amount);
        require_rule(p_count between 1 and 9999 and p_count = trunc(p_count)
                     and trunc(p_approved_on) between trunc(booking_row.booking_date) and trunc(departure_row.departure_date)
                     and trunc(p_first_due) >= trunc(p_approved_on),
                     -20110, 'Specify valid approval, first due date and instalment count.');
        require_rule(p_amount <= sale_total(p_booking) - amount_paid(p_booking),
                     -20110, 'Plan amount exceeds the outstanding balance.');
        select count(*) into plan_count from instalment_plan where booking_id = p_booking;
        require_rule(plan_count = 0, -20110, 'This booking already has an approved plan.');
        insert into instalment_plan (booking_id, approved_by_staff_id, approval_date, first_instalment_due_date,
                                     number_of_instalments, agreed_plan_amount)
        values (p_booking, p_staff, p_approved_on, p_first_due, p_count, p_amount)
        returning instalment_plan_id into p_plan_id;
        write_audit(p_staff,'INSTALMENT_PLAN',number_text(p_plan_id),'AGREED_PLAN_AMOUNT',
                    'INSERT',null,number_text(p_amount));
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure issue_invoice(p_staff number, p_booking number, p_invoice_no varchar2, p_issued_on date, p_terms varchar2) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        total number;
        invoice_count number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'SALES|ACCOUNTS|MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        require_rule(booking_row.booking_status = 'CONFIRMED' and trim(p_invoice_no) is not null
                     and trim(p_terms) is not null
                     and trunc(p_issued_on) between trunc(booking_row.booking_date) and trunc(departure_row.departure_date),
                     -20112, 'Invoice needs a paid booking, a valid issue date, a number and a terms version.');
        select count(*) into invoice_count from invoice where booking_id = p_booking;
        require_rule(invoice_count = 0, -20112, 'This booking already has an issued invoice.');
        total := booked_total(p_booking);
        require_money(total);
        insert into invoice (invoice_no, booking_id, issue_date, terms_version, invoice_total)
        values (trim(p_invoice_no),p_booking,p_issued_on,trim(p_terms),total);
        write_audit(p_staff,'INVOICE',trim(p_invoice_no),'INVOICE_TOTAL','INSERT',null,number_text(total));
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure add_insurance(p_staff number, p_booking number, p_customer number, p_policy_no varchar2, p_insurance_id out number) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        matching_passenger number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        select count(*) into matching_passenger from booking_passenger
         where booking_id = p_booking and customer_id = p_customer;
        require_rule(matching_passenger = 1 and trim(p_policy_no) is not null,
                     -20116, 'Insurance needs a policy number and the matching booking passenger.');
        insert into insurance (booking_id, customer_id, policy_no)
        values (p_booking, p_customer, trim(p_policy_no)) returning insurance_id into p_insurance_id;
        write_audit(p_staff,'INSURANCE',number_text(p_insurance_id),'INSURANCE_VERIFIED','INSERT',null,'N');
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure verify_insurance(p_staff number, p_booking number, p_customer number) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        insurance_key number;
        previous_flag insurance.insurance_verified%type;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'OPERATIONS|MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        select insurance_id, insurance_verified into insurance_key, previous_flag from insurance
         where booking_id = p_booking and customer_id = p_customer;
        if previous_flag = 'N' then
            update insurance set insurance_verified = 'Y' where insurance_id = insurance_key;
            write_audit(p_staff,'INSURANCE',number_text(insurance_key),'INSURANCE_VERIFIED','UPDATE','N','Y');
        end if;
    exception
        when no_data_found then
            rollback to bh_operation;
            raise_application_error(-20116,'This booking passenger has no insurance policy.');
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure cancel_booking(p_staff number, p_booking number, p_cancelled_on date, p_reason varchar2, p_cancellation_id out number) is
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        days_to_departure number;
        tier_count number;
        tier_id number;
        percentage number;
        later_payments number;
        paid number;
        charge number;
        refundable number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'ACCOUNTS|MANAGER');
        lock_booking(p_booking, booking_row, departure_row);
        require_active(booking_row, departure_row);
        require_rule(trunc(p_cancelled_on) between trunc(booking_row.booking_date) and trunc(departure_row.departure_date),
                     -20113, 'Cancellation date must fall between booking and departure.');
        days_to_departure := trunc(departure_row.departure_date) - trunc(p_cancelled_on);
        select count(*), min(policy_id), min(charge_percentage) into tier_count, tier_id, percentage
          from cancellation_policy
         where days_to_departure >= min_days_before_departure
           and (max_days_before_departure is null or days_to_departure <= max_days_before_departure);
        require_rule(tier_count = 1, -20113, 'No single cancellation policy tier applies. Check for gaps or overlaps.');
        select count(*) into later_payments from payment
         where booking_id = p_booking and payment_status = 'CONFIRMED' and trunc(payment_date) > trunc(p_cancelled_on);
        require_rule(later_payments = 0, -20113, 'Cancellation cannot predate a confirmed payment.');
        paid := amount_paid(p_booking);
        charge := round(paid * percentage / 100, 2);
        refundable := paid - charge;
        insert into cancellation (booking_id, policy_id, cancellation_date, cancellation_reason,
                                  cancellation_charge, refundable_amount)
        values (p_booking,tier_id,p_cancelled_on,trim(p_reason),charge,refundable)
        returning cancellation_id into p_cancellation_id;
        update booking set booking_status = 'CANCELLED' where booking_id = p_booking;
        write_audit(p_staff,'CANCELLATION',number_text(p_cancellation_id),'CANCELLATION_CHARGE',
                    'INSERT',null,number_text(charge));
        write_audit(p_staff,'CANCELLATION',number_text(p_cancellation_id),'REFUNDABLE_AMOUNT',
                    'INSERT',null,number_text(refundable));
        write_audit(p_staff,'BOOKING',number_text(p_booking),'BOOKING_STATUS','UPDATE',
                    booking_row.booking_status,'CANCELLED');
    exception
        when others then
            rollback to bh_operation;
            raise;
    end;

    procedure record_refund(p_staff number, p_cancellation number, p_refunded_on date, p_amount number,
                            p_letter_no varchar2, p_refund_id out number) is
        booking_key number;
        booking_row booking%rowtype;
        departure_row departure%rowtype;
        cancellation_row cancellation%rowtype;
        refund_count number;
    begin
        savepoint bh_operation;
        require_role(p_staff, 'ACCOUNTS|MANAGER');
        require_money(p_amount, p_allow_zero => true);
        select booking_id into booking_key from cancellation where cancellation_id = p_cancellation;
        lock_booking(booking_key, booking_row, departure_row);
        select * into cancellation_row from cancellation where cancellation_id = p_cancellation for update;
        select count(*) into refund_count from refund where cancellation_id = p_cancellation;
        require_rule(booking_row.booking_status = 'CANCELLED' and refund_count = 0
                     and p_amount <= cancellation_row.refundable_amount and trim(p_letter_no) is not null
                     and trunc(p_refunded_on) >= trunc(cancellation_row.cancellation_date),
                     -20114, 'Refund needs an unrefunded cancellation, a valid date, a letter and an amount within the balance.');
        insert into refund (cancellation_id, refund_date, refund_amount, refund_letter_no)
        values (p_cancellation, p_refunded_on, p_amount, trim(p_letter_no))
        returning refund_id into p_refund_id;
        write_audit(p_staff,'REFUND',number_text(p_refund_id),'REFUND_AMOUNT','INSERT',null,number_text(p_amount));
        write_audit(p_staff,'REFUND',number_text(p_refund_id),'REFUND_LETTER_NO','INSERT',null,trim(p_letter_no));
    exception
        when no_data_found then
            rollback to bh_operation;
            raise_application_error(-20102, 'Cancellation does not exist.');
        when others then
            rollback to bh_operation;
            raise;
    end;
end bh_operations;
/
