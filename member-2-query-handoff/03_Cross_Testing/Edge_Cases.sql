-- Best Holiday | WIA2001 Assignment 2 | Member 2 cross-testing of Member 3 (05_queries_join_aggregate.sql)
-- Edge cases. Run in Oracle APEX SQL Commands after 01_ddl_create.sql and 03_dml_insert.sql.

-- T-A05-E | M3-A05 with the HAVING limit raised to 5, so no customer qualifies (expect no rows, no error)
SELECT c.customer_id, c.customer_name, COUNT(b.booking_id) AS successful_bookings
FROM customer c
INNER JOIN booking b ON b.customer_id = c.customer_id
WHERE b.booking_status IN ('CONFIRMED', 'COMPLETED')
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(b.booking_id) >= 5
ORDER BY successful_bookings DESC, c.customer_id;
