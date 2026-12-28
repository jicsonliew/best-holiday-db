# Best Holiday · Member 1 cross-testing

**Reviewer** Liew Jicson (Member 4)<br>
**Environment** Oracle APEX 26.2.2, SQL Workshop, 28 December 2026<br>
**Source** [Member 1 UPDATE and DELETE](https://github.com/jicsonliew/best-holiday-db/blob/bc4d62a4764f3a05d637e9b33f4e4f78965ca6a2/member-1-dml-handoff/01_Scripts/04_dml_update_delete.sql)

[Oracle APEX results screenshot](Screenshots/Oracle_APEX_Results.png) · Saved run, rendered from the APEX print view with the account footer omitted.

**All 17 tests passed.** Oracle reported 137 successful script statements and zero unhandled errors. D-02 passed because the foreign key blocked deletion. D-03 removed 15 rows across eight tables. D-04 restored all 15 and preserved the earlier committed changes.

The test script created a clean copy using Member 4's DDL and Member 1's seed, with the prefix `M4X28_` on test tables and constraints. Oracle checked 20 tables, 22 foreign keys and 113 seed rows. The claim of 104 rows in the seed comment needs correction.

Each standalone change was committed before the next test. U-06 inserted an audit entry. The eight deletes ran in one transaction with a count after each statement. The original block was then replayed with only the table names prefixed. The [APEX export with the workspace name removed](APEX_Results.csv) records the before and after values, affected counts and rollback checks. The table below uses the original SQL names.

| Test ID | What is tested | SQL used | Expected | Actual in Oracle APEX | Result | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| U-01 | Customer 1006 phone | `UPDATE customer SET phone_number = '012-1234567' WHERE customer_id = 1006` | 012-7788990 → 012-1234567 (1 affected) | 012-7788990 → 012-1234567 (1 affected) | Pass | [APEX export](APEX_Results.csv) |
| U-02 | Departure 1004 price (MYR) | `UPDATE departure SET package_price = 2588.00 WHERE departure_id = 1004` | 2388 → 2588 (1 affected) | 2388 → 2588 (1 affected) | Pass | [APEX export](APEX_Results.csv) |
| U-03 | Room surcharges (MYR) | `UPDATE room_type SET extra_charge = extra_charge + 50 WHERE extra_charge > 0` | Double=0, Single=600, Triple=150, Twin=0 → Double=0, Single=650, Triple=200, Twin=0 (2 affected) | Double=0, Single=600, Triple=150, Twin=0 → Double=0, Single=650, Triple=200, Twin=0 (2 affected) | Pass | [APEX export](APEX_Results.csv) |
| U-04 | Pending bookings before December and December control | `UPDATE booking SET booking_status = 'CONFIRMED' WHERE booking_status = 'PENDING' AND booking_date < DATE '2026-12-01'` | 1002=PENDING, 1006=PENDING, 1008=PENDING → 1002=CONFIRMED, 1006=CONFIRMED, 1008=PENDING (2 affected) | 1002=PENDING, 1006=PENDING, 1008=PENDING → 1002=CONFIRMED, 1006=CONFIRMED, 1008=PENDING (2 affected) | Pass | [APEX export](APEX_Results.csv) |
| U-05 | Insurance 1003 verification | `UPDATE insurance SET insurance_verified = 'Y' WHERE insurance_id = 1003` | N → Y (1 affected) | N → Y (1 affected) | Pass | [APEX export](APEX_Results.csv) |
| U-06 | Price audit entry (INSERT) | `INSERT INTO audit_log (staff_id, table_name, record_id, column_name, action_type, old_value, new_value) VALUES (1000, 'DEPARTURE', '1004', 'PACKAGE_PRICE', 'UPDATE', '2388', '2588')` | none → 1000 UPDATE 2388 to 2588 (1 affected) | none → 1000 UPDATE 2388 to 2588 (1 affected) | Pass | [APEX export](APEX_Results.csv) |
| D-01 | Departure audit rows and other audit rows | `DELETE FROM audit_log WHERE table_name = 'DEPARTURE'` | BOOKING=1000, CANCELLATION=1000, DEPARTURE=1000, DEPARTURE=1004 → BOOKING=1000, CANCELLATION=1000 (2 affected) | BOOKING=1000, CANCELLATION=1000, DEPARTURE=1000, DEPARTURE=1004 → BOOKING=1000, CANCELLATION=1000 (2 affected) | Pass | [APEX export](APEX_Results.csv) |
| D-02 | Referenced customer 1001 | `DELETE FROM customer WHERE customer_id = 1001` | ORA-02292 and customer 1001 retained | ORA-02292 on FK_PASSENGER_CUSTOMER. Customer 1001 retained. | Pass | [APEX export](APEX_Results.csv) |
| D-03.1 | Delete insurance_family_member rows | `DELETE FROM insurance_family_member WHERE insurance_id IN (SELECT insurance_id FROM insurance WHERE booking_id IN (1001, 1008))` | 2 → 0 (2 affected) | 2 → 0 (2 affected) → Restored: 2 | Pass | [APEX export](APEX_Results.csv) |
| D-03.2 | Delete insurance rows | `DELETE FROM insurance WHERE booking_id IN (1001, 1008)` | 2 → 0 (2 affected) | 2 → 0 (2 affected) → Restored: 2 | Pass | [APEX export](APEX_Results.csv) |
| D-03.3 | Delete booking_passenger rows | `DELETE FROM booking_passenger WHERE booking_id IN (1001, 1008)` | 4 → 0 (4 affected) | 4 → 0 (4 affected) → Restored: 4 | Pass | [APEX export](APEX_Results.csv) |
| D-03.4 | Delete payment rows | `DELETE FROM payment WHERE booking_id IN (1001, 1008)` | 2 → 0 (2 affected) | 2 → 0 (2 affected) → Restored: 2 | Pass | [APEX export](APEX_Results.csv) |
| D-03.5 | Delete instalment_plan rows | `DELETE FROM instalment_plan WHERE booking_id IN (1001, 1008)` | 1 → 0 (1 affected) | 1 → 0 (1 affected) → Restored: 1 | Pass | [APEX export](APEX_Results.csv) |
| D-03.6 | Delete invoice rows | `DELETE FROM invoice WHERE booking_id IN (1001, 1008)` | 1 → 0 (1 affected) | 1 → 0 (1 affected) → Restored: 1 | Pass | [APEX export](APEX_Results.csv) |
| D-03.7 | Delete booking rows | `DELETE FROM booking WHERE customer_id = 1001` | 2 → 0 (2 affected) | 2 → 0 (2 affected) → Restored: 2 | Pass | [APEX export](APEX_Results.csv) |
| D-03.8 | Delete customer rows | `DELETE FROM customer WHERE customer_id = 1001` | 1 → 0 (1 affected) | 1 → 0 (1 affected) → Restored: 1 | Pass | [APEX export](APEX_Results.csv) |
| D-04 | Rollback and replay | `ROLLBACK` | Restore all 15 deleted rows and retain earlier changes | All 16 comparisons matched after rollback and again after replay. | Pass | [APEX export](APEX_Results.csv) |
