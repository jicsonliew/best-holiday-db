-- A field marked ? is expected to be nullable. Unmarked fields must be NOT NULL.
-- Compare the exact table and column sets, including nullability, to ERD v3.
declare
    differences pls_integer := 0;
    first_difference varchar2(1000);
begin
    for mismatch in (
        with expected as (
            select column_value as signature
              from table(sys.odcivarchar2list(
                'AGENT:AGENT_ID,AGENT_NAME,CONTACT_NUMBER?',
                'AUDIT_LOG:AUDIT_ID,STAFF_ID,TABLE_NAME,RECORD_ID,COLUMN_NAME,ACTION_TYPE,OLD_VALUE?,NEW_VALUE?,ACTION_DATETIME',
                'BOOKING:BOOKING_ID,CUSTOMER_ID,DEPARTURE_ID,STAFF_ID,AGENT_ID?,BOOKING_DATE,BOOKING_STATUS',
                'BOOKING_PASSENGER:BOOKING_ID,CUSTOMER_ID,ROOM_TYPE_ID,PRICE_AT_BOOKING',
                'CANCELLATION:CANCELLATION_ID,BOOKING_ID,POLICY_ID,CANCELLATION_DATE,CANCELLATION_REASON?,CANCELLATION_CHARGE,REFUNDABLE_AMOUNT',
                'CANCELLATION_POLICY:POLICY_ID,MIN_DAYS_BEFORE_DEPARTURE,MAX_DAYS_BEFORE_DEPARTURE?,CHARGE_PERCENTAGE',
                'CUSTOMER:CUSTOMER_ID,CUSTOMER_NAME,IC_NUMBER?,PHONE_NUMBER?,PASSPORT_NUMBER,PASSPORT_EXPIRY_DATE',
                'DEPARTMENT:DEPARTMENT_ID,DEPARTMENT_NAME',
                'DEPARTURE:DEPARTURE_ID,PACKAGE_ID,TOUR_LEADER_ID?,DEPARTURE_DATE,RETURN_DATE,PACKAGE_PRICE,MAXIMUM_CAPACITY,MINIMUM_GROUP_SIZE,TOUR_LEADER_MIN_SIZE,DEPARTURE_STATUS',
                'FLIGHT:FLIGHT_ID,DEPARTURE_ID,FLIGHT_LEG,FLIGHT_NO,DEPART_DATETIME,ARRIVE_DATETIME',
                'INSURANCE:INSURANCE_ID,BOOKING_ID,CUSTOMER_ID,POLICY_NO,INSURANCE_VERIFIED',
                'INSURANCE_FAMILY_MEMBER:FAMILY_MEMBER_ID,INSURANCE_ID,MEMBER_NAME,RELATIONSHIP?,PASSPORT_NUMBER?',
                'INSTALMENT_PLAN:INSTALMENT_PLAN_ID,BOOKING_ID,APPROVED_BY_STAFF_ID,APPROVAL_DATE,FIRST_INSTALMENT_DUE_DATE,NUMBER_OF_INSTALMENTS,AGREED_PLAN_AMOUNT',
                'INVOICE:INVOICE_NO,BOOKING_ID,ISSUE_DATE,TERMS_VERSION,INVOICE_TOTAL',
                'PAYMENT:PAYMENT_ID,BOOKING_ID,RECEIPT_NUMBER?,PAYMENT_DATE,PAYMENT_TYPE,PAYMENT_AMOUNT,PAYMENT_METHOD,PAYMENT_CONTEXT,PAYMENT_STATUS',
                'REFUND:REFUND_ID,CANCELLATION_ID,REFUND_DATE,REFUND_AMOUNT,REFUND_LETTER_NO',
                'ROOM_TYPE:ROOM_TYPE_ID,ROOM_TYPE_NAME,DESCRIPTION?,EXTRA_CHARGE',
                'STAFF:STAFF_ID,DEPARTMENT_ID,ROLE_ID,STAFF_NAME,USERNAME,PASSWORD_HASH',
                'STAFF_ROLE:ROLE_ID,ROLE_NAME,ACCESS_LEVEL',
                'TOUR_PACKAGE:PACKAGE_ID,PACKAGE_NAME,DESTINATION,ITINERARY?,HOTEL_NAME?,MEALS_INCLUDED?,AIR_TICKET_INCLUDED,ADMISSION_INCLUDED'
              ))
        ), actual as (
            select t.table_name || ':' ||
                   listagg(c.column_name || case when c.nullable = 'Y' then '?' end, ',')
                       within group (order by c.column_id) as signature
              from user_tables t
              join user_tab_columns c on c.table_name = t.table_name
             group by t.table_name
        )
        select case when a.signature is null then 'Missing ' || e.signature
                    else 'Unexpected ' || a.signature end as message
          from expected e full outer join actual a on a.signature = e.signature
         where a.signature is null or e.signature is null
         order by 1
    ) loop
        differences := differences + 1;
        if first_difference is null then
            first_difference := mismatch.message;
        end if;
        dbms_output.put_line(mismatch.message);
    end loop;

    if differences <> 0 then
        raise_application_error(-20030, 'Table/column mismatch: ' || first_difference);
    end if;
    dbms_output.put_line('PASS S01: exact 20 tables, expected columns and nullability.');
end;
/

-- Compare all 20 PKs, 15 unique constraints and 22 FKs. Count the two
-- insurance columns as one FK and check the referenced column order.
declare
    differences pls_integer := 0;
    first_difference varchar2(1000);
begin
    for mismatch in (
        with expected as (
            select column_value as signature
              from table(sys.odcivarchar2list(
                'P:AGENT:AGENT_ID',
                'P:AUDIT_LOG:AUDIT_ID',
                'P:BOOKING:BOOKING_ID',
                'P:BOOKING_PASSENGER:BOOKING_ID,CUSTOMER_ID',
                'P:CANCELLATION:CANCELLATION_ID',
                'P:CANCELLATION_POLICY:POLICY_ID',
                'P:CUSTOMER:CUSTOMER_ID',
                'P:DEPARTMENT:DEPARTMENT_ID',
                'P:DEPARTURE:DEPARTURE_ID',
                'P:FLIGHT:FLIGHT_ID',
                'P:INSURANCE:INSURANCE_ID',
                'P:INSURANCE_FAMILY_MEMBER:FAMILY_MEMBER_ID',
                'P:INSTALMENT_PLAN:INSTALMENT_PLAN_ID',
                'P:INVOICE:INVOICE_NO',
                'P:PAYMENT:PAYMENT_ID',
                'P:REFUND:REFUND_ID',
                'P:ROOM_TYPE:ROOM_TYPE_ID',
                'P:STAFF:STAFF_ID',
                'P:STAFF_ROLE:ROLE_ID',
                'P:TOUR_PACKAGE:PACKAGE_ID',
                'U:CANCELLATION:BOOKING_ID',
                'U:CUSTOMER:IC_NUMBER',
                'U:CUSTOMER:PASSPORT_NUMBER',
                'U:DEPARTMENT:DEPARTMENT_NAME',
                'U:FLIGHT:DEPARTURE_ID,FLIGHT_LEG,FLIGHT_NO',
                'U:INSURANCE:BOOKING_ID,CUSTOMER_ID',
                'U:INSURANCE:POLICY_NO',
                'U:INSTALMENT_PLAN:BOOKING_ID',
                'U:INVOICE:BOOKING_ID',
                'U:PAYMENT:RECEIPT_NUMBER',
                'U:REFUND:CANCELLATION_ID',
                'U:REFUND:REFUND_LETTER_NO',
                'U:ROOM_TYPE:ROOM_TYPE_NAME',
                'U:STAFF:USERNAME',
                'U:STAFF_ROLE:ROLE_NAME',
                'R:AUDIT_LOG:STAFF_ID>STAFF:STAFF_ID',
                'R:BOOKING:AGENT_ID>AGENT:AGENT_ID',
                'R:BOOKING:CUSTOMER_ID>CUSTOMER:CUSTOMER_ID',
                'R:BOOKING:DEPARTURE_ID>DEPARTURE:DEPARTURE_ID',
                'R:BOOKING:STAFF_ID>STAFF:STAFF_ID',
                'R:BOOKING_PASSENGER:BOOKING_ID>BOOKING:BOOKING_ID',
                'R:BOOKING_PASSENGER:CUSTOMER_ID>CUSTOMER:CUSTOMER_ID',
                'R:BOOKING_PASSENGER:ROOM_TYPE_ID>ROOM_TYPE:ROOM_TYPE_ID',
                'R:CANCELLATION:BOOKING_ID>BOOKING:BOOKING_ID',
                'R:CANCELLATION:POLICY_ID>CANCELLATION_POLICY:POLICY_ID',
                'R:DEPARTURE:PACKAGE_ID>TOUR_PACKAGE:PACKAGE_ID',
                'R:DEPARTURE:TOUR_LEADER_ID>STAFF:STAFF_ID',
                'R:FLIGHT:DEPARTURE_ID>DEPARTURE:DEPARTURE_ID',
                'R:INSURANCE:BOOKING_ID,CUSTOMER_ID>BOOKING_PASSENGER:BOOKING_ID,CUSTOMER_ID',
                'R:INSURANCE_FAMILY_MEMBER:INSURANCE_ID>INSURANCE:INSURANCE_ID',
                'R:INSTALMENT_PLAN:APPROVED_BY_STAFF_ID>STAFF:STAFF_ID',
                'R:INSTALMENT_PLAN:BOOKING_ID>BOOKING:BOOKING_ID',
                'R:INVOICE:BOOKING_ID>BOOKING:BOOKING_ID',
                'R:PAYMENT:BOOKING_ID>BOOKING:BOOKING_ID',
                'R:REFUND:CANCELLATION_ID>CANCELLATION:CANCELLATION_ID',
                'R:STAFF:DEPARTMENT_ID>DEPARTMENT:DEPARTMENT_ID',
                'R:STAFF:ROLE_ID>STAFF_ROLE:ROLE_ID'
              ))
        ), key_columns as (
            select c.constraint_name, c.constraint_type, c.table_name, c.r_owner,
                   c.r_constraint_name, c.status, c.validated, c.deferrable, c.delete_rule,
                   listagg(cc.column_name, ',') within group (order by cc.position) as columns_csv
              from user_constraints c
              join user_cons_columns cc on cc.constraint_name = c.constraint_name
                                       and cc.table_name = c.table_name
             where c.constraint_type in ('P', 'U', 'R')
             group by c.constraint_name, c.constraint_type, c.table_name, c.r_owner,
                      c.r_constraint_name, c.status, c.validated, c.deferrable, c.delete_rule
        ), actual as (
            select k.constraint_type || ':' || k.table_name || ':' || k.columns_csv ||
                   case when k.constraint_type = 'R' then '>' || p.table_name || ':' || p.columns_csv end
                       as signature,
                   k.status, k.validated, k.deferrable, k.delete_rule
              from key_columns k
              left join key_columns p on p.constraint_name = k.r_constraint_name and k.r_owner = user
        ), valid_signatures as (
            select signature, count(*) as instances
              from actual
             where status = 'ENABLED' and validated = 'VALIDATED'
               and deferrable = 'NOT DEFERRABLE' and (delete_rule is null or delete_rule = 'NO ACTION')
             group by signature
        )
        select case when a.signature is null then 'Missing or inactive ' || e.signature
                    when e.signature is null then 'Unexpected ' || a.signature
                    else 'Duplicate ' || a.signature end as message
          from expected e full outer join valid_signatures a on a.signature = e.signature
         where a.signature is null or e.signature is null or a.instances <> 1
        union all
        select 'Invalid constraint state for ' || signature
          from actual
         where status <> 'ENABLED' or validated <> 'VALIDATED'
            or deferrable <> 'NOT DEFERRABLE' or delete_rule in ('CASCADE', 'SET NULL')
    ) loop
        differences := differences + 1;
        if first_difference is null then
            first_difference := mismatch.message;
        end if;
        dbms_output.put_line(mismatch.message);
    end loop;

    if differences <> 0 then
        raise_application_error(-20031, 'Key mismatch: ' || first_difference);
    end if;
    dbms_output.put_line('PASS S02: 20 primary keys, 15 unique constraints and 22 foreign keys.');
end;
/
