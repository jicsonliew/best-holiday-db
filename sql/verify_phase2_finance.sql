prompt Phase 2 group confirmation, accounts, insurance and refunds

savepoint before_phase2_finance;

declare
    departure_key number;
    booking_key number;
    cancellation_key number;
    payment_key number;
    pending_key number;
    plan_key number;
    insurance_key number;
    refund_key number;
    row_count number;
    before_audit number;
    current_status varchar2(20);
    flag varchar2(1);
    a number;
    b number;
    c number;
    d number;

    procedure verify(p_ok boolean, p_case varchar2) is
    begin
        if p_ok then
            dbms_output.put_line('PASS ' || p_case);
        else
            raise_application_error(-20290, 'Failed ' || p_case);
        end if;
    end;

    procedure expect_unchanged(p_statement varchar2, p_id number, p_code number, p_case varchar2) is
        result_code number := 0;
        row_signature varchar2(200);
        after_signature varchar2(200);
    begin
        select (select count(*) from payment) || '/' || (select count(*) from refund) || '/' ||
               (select count(*) from cancellation) || '/' || (select count(*) from invoice) || '/' ||
               (select count(*) from instalment_plan) || '/' || (select count(*) from insurance) || '/' ||
               (select count(*) from audit_log) into row_signature from dual;
        begin
            execute immediate p_statement using p_id;
        exception
            when others then
                result_code := sqlcode;
                if result_code <> p_code then raise; end if;
        end;
        select (select count(*) from payment) || '/' || (select count(*) from refund) || '/' ||
               (select count(*) from cancellation) || '/' || (select count(*) from invoice) || '/' ||
               (select count(*) from instalment_plan) || '/' || (select count(*) from insurance) || '/' ||
               (select count(*) from audit_log) into after_signature from dual;
        verify(result_code = p_code and row_signature = after_signature, p_case || ' (' || p_code || ')');
    end;
begin
    insert into departure (package_id, departure_date, return_date, package_price, maximum_capacity,
                           minimum_group_size, tour_leader_min_size)
    values (1,date '2031-08-30',date '2031-09-03',1000,4,2,2) returning departure_id into departure_key;
    insert into flight (departure_id,flight_leg,flight_no,depart_datetime,arrive_datetime)
    values (departure_key,'OUTBOUND','P2-OUT',timestamp '2031-08-30 08:00:00 +08:00',
            timestamp '2031-08-30 12:00:00 +08:00');
    insert into flight (departure_id,flight_leg,flight_no,depart_datetime,arrive_datetime)
    values (departure_key,'RETURN','P2-RET',timestamp '2031-09-03 08:00:00 +08:00',
            timestamp '2031-09-03 12:00:00 +08:00');

    bh_operations.create_booking(1,1,departure_key,date '2031-08-01',
        sys.odcinumberlist(1,2),sys.odcinumberlist(1,4),booking_key);
    expect_unchanged('begin bh_operations.confirm_departure(2,:id,2); end;',
                     departure_key,-20115,'P06 pending passengers do not count toward group confirmation');
    bh_operations.record_payment(1,booking_key,date '2031-08-02','DEPOSIT',500,'CHEQUE',null,pending_key,p_status=>'PENDING');
    select booking_status,confirmed_paid into current_status,a from bh_booking_balances where booking_id=booking_key;
    verify(current_status='PENDING' and a=0,'P06 pending receipt is excluded from paid amount');
    bh_operations.resolve_payment(3,pending_key,'CONFIRMED','P2-ACC-DEPOSIT');
    select booking_status,first_deposit,confirmed_paid into current_status,a,b from bh_booking_balances where booking_id=booking_key;
    verify(current_status='CONFIRMED' and a=500 and b=500,'P06 verifying a receipt confirms the booking');

    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_payment(3,:id,date '2031-08-03','BALANCE',10,'CASH','P2-EARLY-BALANCE',id);
        end; ~',booking_key,-20109,'P07 balance requires group confirmation');
    expect_unchanged('begin bh_operations.confirm_departure(2,:id); end;',
                     departure_key,-20115,'P07 group at leader threshold needs an assigned leader');
    bh_operations.confirm_departure(2,departure_key,2);
    select departure_status,tour_leader_id,confirmed_passengers into current_status,a,b
      from bh_departure_occupancy where departure_id=departure_key;
    verify(current_status='CONFIRMED' and a=2 and b=2,'P07 eligible group confirmed with a leader');

    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_payment(3,:id,date '2031-08-03','INSTALMENT',10,'CASH','P2-NO-PLAN',id);
        end; ~',booking_key,-20110,'P08 instalment requires an approved plan');
    expect_unchanged(q'~ declare id number; begin
        bh_operations.approve_instalment_plan(3,:id,date '2031-08-03',date '2031-08-05',2,500,id);
        end; ~',booking_key,-20101,'P08 only a manager can approve a plan');
    expect_unchanged(q'~ declare id number; begin
        bh_operations.approve_instalment_plan(4,:id,date '2031-08-03',date '2031-08-05',2,2000,id);
        end; ~',booking_key,-20110,'P08 plan cannot exceed outstanding amount');
    bh_operations.approve_instalment_plan(4,booking_key,date '2031-08-03',date '2031-08-05',2,500,plan_key);
    select approved_by_staff_id, number_of_instalments, agreed_plan_amount into a,b,c
      from instalment_plan where instalment_plan_id=plan_key;
    verify(a=4 and b=2 and c=500,'P08 manager approved two monthly instalments totalling 500');
    expect_unchanged(q'~ declare id number; begin
        bh_operations.approve_instalment_plan(4,:id,date '2031-08-03',date '2031-08-05',2,300,id);
        end; ~',booking_key,-20110,'P08 second plan rejected');

    bh_operations.issue_invoice(3,booking_key,'P2-ACC-INVOICE',date '2031-08-04','DEMO-P2-V1');
    expect_unchanged(q'~ begin
        bh_operations.issue_invoice(3,:id,'P2-ACC-DUPLICATE',date '2031-08-04','DEMO-P2-V1');
        end; ~',booking_key,-20112,'P09 second invoice rejected');
    expect_unchanged('begin bh_operations.set_departure_price(1,:id,1250); end;',
                     departure_key,-20101,'P09 sales staff cannot change prices');
    bh_operations.set_departure_price(4,departure_key,1250);
    select invoice_total,booked_amount into a,b from bh_booking_balances where booking_id=booking_key;
    verify(a=2100 and b=2100,'P09 repricing preserves both agreed prices and the issued invoice');

    savepoint before_payment_transaction;
    select count(*) into before_audit from audit_log;
    begin
        bh_operations.record_payment(3,booking_key,date '2031-08-04','BALANCE',80,'CASH','P2-COMPOSED-FAIL',payment_key);
        bh_operations.issue_invoice(3,booking_key,'P2-ACC-DUPLICATE',date '2031-08-04','DEMO-P2-V1');
        raise_application_error(-20290,'Expected the composed transaction to fail.');
    exception
        when others then
            if sqlcode <> -20112 then raise; end if;
            rollback to before_payment_transaction;
    end;
    select count(*) into row_count from payment where receipt_number='P2-COMPOSED-FAIL';
    select count(*) into a from audit_log;
    verify(row_count=0 and a=before_audit,'P10 caller rolled back a posted payment and its audit after a later failure');

    bh_operations.record_payment(3,booking_key,date '2031-08-05','INSTALMENT',200,'BANK_TRANSFER','P2-INST-1',payment_key);
    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_payment(3,:id,date '2031-08-06','INSTALMENT',310,'BANK_TRANSFER','P2-INST-LIMIT',id);
        end; ~',booking_key,-20110,'P10 reject instalments beyond the approved amount');
    bh_operations.record_payment(3,booking_key,date '2031-08-06','INSTALMENT',300,'BANK_TRANSFER','P2-INST-2',payment_key);
    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_payment(3,:id,date '2031-08-07','INSTALMENT',1,'CASH','P2-INST-EXTRA',id);
        end; ~',booking_key,-20110,'P10 additional instalment rejected');
    bh_operations.record_payment(3,booking_key,date '2031-08-07','DEPOSIT',100,'CASH','P2-DEP-2',payment_key);
    bh_operations.record_payment(3,booking_key,date '2031-08-08','BALANCE',400,'CASH','P2-ACC-BALANCE',payment_key);
    bh_operations.record_payment(3,booking_key,date '2031-08-09','BALANCE',999,'CHEQUE',null,pending_key,p_status=>'PENDING');
    expect_unchanged(q'~ begin bh_operations.resolve_payment(3,:id,'CONFIRMED','P2-ACC-OVERPAY'); end; ~',
                     pending_key,-20111,'P10 reject late payment confirmation above outstanding');
    select payment_status into current_status from payment where payment_id=pending_key;
    verify(current_status='PENDING','P10 rejected confirmation preserves the pending payment');
    bh_operations.resolve_payment(3,pending_key,'VOID');
    select passenger_count,first_deposit,confirmed_paid,outstanding_balance into a,b,c,d
      from bh_booking_balances where booking_id=booking_key;
    verify(a=2 and b=500 and c=1500 and d=600,'P11 two passengers and five receipts yield paid 1500 and due 600');
    select count(*),sum(i.invoice_total),sum(i.confirmed_paid),sum(i.outstanding_balance) into a,b,c,d
      from bh_invoice_details i where i.booking_id=booking_key;
    verify(a=1 and b=2100 and c=1500 and d=600,'P11 invoice header remains one row with two legs and several receipts');

    expect_unchanged(q'~ declare id number; begin bh_operations.add_insurance(2,:id,3,'P2-WRONG',id); end; ~',
                     booking_key,-20116,'P12 existing customer without the matching passenger is rejected');
    bh_operations.add_insurance(2,booking_key,1,'P2-POL-1',insurance_key);
    bh_operations.add_insurance(2,booking_key,2,'P2-POL-2',insurance_key);
    bh_operations.verify_insurance(2,booking_key,1);
    select documents_ready,verified_count into flag,a from bh_travel_readiness where booking_id=booking_key;
    verify(flag='N' and a=1,'P12 a remaining unverified passenger blocks document readiness');
    bh_operations.verify_insurance(2,booking_key,2);
    select documents_ready,verified_count into flag,a from bh_travel_readiness where booking_id=booking_key;
    verify(flag='Y' and a=2,'P12 two composite-key verified policies make documents ready');

    savepoint before_policy_test;
    bh_operations.cancel_booking(3,booking_key,date '2031-08-16','Fictional 14-day boundary',cancellation_key);
    select policy_id,cancellation_charge into a,b from cancellation where cancellation_id=cancellation_key;
    verify(a=2 and b=600,'P13 day 14 uses the 40 percent tier');
    rollback to before_policy_test;

    insert into cancellation_policy(min_days_before_departure,max_days_before_departure,charge_percentage)
    values (15,15,25);
    expect_unchanged(q'~ declare id number; begin
        bh_operations.cancel_booking(3,:id,date '2031-08-15','Overlap',id);
        end; ~',booking_key,-20113,'P13 overlapping tiers halt cancellation');
    rollback to before_policy_test;

    update cancellation_policy set min_days_before_departure=16 where policy_id=3;
    expect_unchanged(q'~ declare id number; begin
        bh_operations.cancel_booking(3,:id,date '2031-08-15','Gap',id);
        end; ~',booking_key,-20113,'P13 missing tier halts cancellation');
    rollback to before_policy_test;

    bh_operations.cancel_booking(3,booking_key,date '2031-08-15','Fictional 15-day boundary',cancellation_key);
    select policy_id,cancellation_charge,refundable_amount into a,b,c from cancellation where cancellation_id=cancellation_key;
    verify(a=3 and b=300 and c=1200,'P13 day 15 charges 20 percent of 1500 and records 1200 refundable');
    select reserved_seats,remaining_seats into a,b from bh_departure_occupancy where departure_id=departure_key;
    verify(a=0 and b=4,'P13 cancellation released both reserved seats');

    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_refund(3,:id,date '2031-08-17',1200.01,'P2-TOO-MUCH',id);
        end; ~',cancellation_key,-20114,'P14 amount above refundable rejected without refund or audit');
    expect_unchanged(q'~ declare id number; begin
        bh_operations.record_refund(3,:id,date '2031-08-17',1150,'DEMO-REF-001',id);
        end; ~',cancellation_key,-1,'P14 duplicate refund letter leaves no refund or audit');

    savepoint before_refund_transaction;
    select count(*) into before_audit from audit_log;
    begin
        bh_operations.record_refund(3,cancellation_key,date '2031-08-17',1150,'P2-ACC-REFUND',refund_key);
        bh_operations.record_refund(3,cancellation_key,date '2031-08-17',20,'P2-DUP-REFUND',refund_key);
        raise_application_error(-20290,'Expected the composed refund transaction to fail.');
    exception
        when others then
            if sqlcode <> -20114 then raise; end if;
            rollback to before_refund_transaction;
    end;
    select count(*) into row_count from refund where cancellation_id=cancellation_key;
    select count(*) into a from audit_log;
    verify(row_count=0 and a=before_audit,'P14 failed composed refund left no disbursement or audit rows');

    bh_operations.record_refund(3,cancellation_key,date '2031-08-17',1150,'P2-ACC-REFUND',refund_key);
    select cancellation_charge,refundable_amount,refund_amount,remaining_refundable_amount into a,b,c,d
      from bh_cancellation_summary where cancellation_id=cancellation_key;
    verify(a=300 and b=1200 and c=1150 and d=50,'P15 report separates charge 300, refundable 1200 and actual 1150');
    select count(*) into row_count from audit_log where staff_id=3 and action_type='INSERT'
     and table_name='REFUND' and record_id=to_char(refund_key,'TM9');
    verify(row_count=2,'P15 refund amount and letter were audited with the staff actor');
end;
/

rollback to before_phase2_finance;
