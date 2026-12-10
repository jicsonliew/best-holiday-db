-- Best Holiday Sdn Bhd | WIA2001 Assignment 2 | Member 4 | 17 December
-- Test only. Connect as a dedicated owner called BH_M4_DDL_TEST in a PDB.
-- Run 01_ddl_create.sql in that empty schema before running this whole file.

-- M4-S01 | Test isolation | Stops the script before any later statement if the session guard fails.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

-- M4-S02 | Test isolation | Refuses to alter or drop tables outside the dedicated disposable schema.
BEGIN
    IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'BH_M4_DDL_TEST'
       OR SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA') <> 'BH_M4_DDL_TEST'
       OR SYS_CONTEXT('USERENV', 'CON_NAME') IN ('CDB$ROOT', 'PDB$SEED')
    THEN
        RAISE_APPLICATION_ERROR(-20004, 'Run only as BH_M4_DDL_TEST in a disposable PDB schema.');
    END IF;
END;
/

-- M4-A01 | Customer contact records | Adds a temporary contact note to demonstrate adding a column.
ALTER TABLE bh_m4_ddl_test.customer ADD (demo_contact_note VARCHAR2(20 CHAR));

-- M4-A02 | Customer contact records | Increases the temporary note limit from 20 to 40 characters.
ALTER TABLE bh_m4_ddl_test.customer MODIFY (demo_contact_note VARCHAR2(40 CHAR));

-- M4-A03 | ERD compatibility | Removes the demonstration column to restore the approved customer structure.
ALTER TABLE bh_m4_ddl_test.customer DROP COLUMN demo_contact_note;

-- Cleanup uses child-first order and does not rely on CASCADE CONSTRAINTS.

-- M4-D01 | Staff accountability | Drops the test table before STAFF.
DROP TABLE bh_m4_ddl_test.audit_log PURGE;

-- M4-D02 | Refund tracking | Drops the test table before CANCELLATION.
DROP TABLE bh_m4_ddl_test.refund PURGE;

-- M4-D03 | Cancellation tracking | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.cancellation PURGE;

-- M4-D04 | Cancellation policies | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.cancellation_policy PURGE;

-- M4-D05 | Invoice tracking | Drops the test table before BOOKING.
DROP TABLE bh_m4_ddl_test.invoice PURGE;

-- M4-D06 | Instalment approvals | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.instalment_plan PURGE;

-- M4-D07 | Payment tracking | Drops the test table before BOOKING.
DROP TABLE bh_m4_ddl_test.payment PURGE;

-- M4-D08 | Family insurance | Drops the test table before INSURANCE.
DROP TABLE bh_m4_ddl_test.insurance_family_member PURGE;

-- M4-D09 | Insurance verification | Drops the test table before BOOKING_PASSENGER.
DROP TABLE bh_m4_ddl_test.insurance PURGE;

-- M4-D10 | Passenger management | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.booking_passenger PURGE;

-- M4-D11 | Booking management | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.booking PURGE;

-- M4-D12 | Room selection | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.room_type PURGE;

-- M4-D13 | Booking channels | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.agent PURGE;

-- M4-D14 | Customer registration | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.customer PURGE;

-- M4-D15 | Flight enquiries | Drops the test table before DEPARTURE.
DROP TABLE bh_m4_ddl_test.flight PURGE;

-- M4-D16 | Departure planning | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.departure PURGE;

-- M4-D17 | Staff access | Drops the test table before its parent tables.
DROP TABLE bh_m4_ddl_test.staff PURGE;

-- M4-D18 | Staff access | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.staff_role PURGE;

-- M4-D19 | Staff access | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.department PURGE;

-- M4-D20 | Tour enquiries | Drops the test parent after its dependent tables.
DROP TABLE bh_m4_ddl_test.tour_package PURGE;
