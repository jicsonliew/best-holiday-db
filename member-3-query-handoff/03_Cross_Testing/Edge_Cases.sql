-- M3-E01 | M2-S02 with a keyword absent from the seed
SELECT package_id, package_name, destination, hotel_name
FROM tour_package
WHERE UPPER(package_name) LIKE UPPER('%atlantis%')
ORDER BY package_name;

-- M3-E02 | M2-S03 with departures on the first and last dates
WITH departure AS (
 SELECT 9001 departure_id, 1000 package_id, DATE '2027-01-01' departure_date, 1000 package_price, 'OPEN' departure_status FROM dual
 UNION ALL SELECT 9002, 1000, DATE '2027-03-31' + 0.5, 1000, 'OPEN' FROM dual
)
SELECT d.departure_id, p.package_name, d.departure_date, d.package_price, d.departure_status
FROM departure d
INNER JOIN tour_package p ON p.package_id = d.package_id
WHERE d.departure_date BETWEEN DATE '2027-01-01' AND DATE '2027-03-31'
ORDER BY d.departure_date;

-- M3-E03 | M2-S05 with pending bookings on the first and last dates
WITH booking AS (
 SELECT 9001 booking_id, 1000 customer_id, DATE '2026-11-01' booking_date, 'PENDING' booking_status FROM dual
 UNION ALL SELECT 9002, 1000, DATE '2026-11-30' + 0.5, 'PENDING' FROM dual
)
SELECT b.booking_id, c.customer_name, c.phone_number, b.booking_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
WHERE b.booking_status = 'PENDING'
  AND b.booking_date BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
ORDER BY b.booking_date;

-- M3-E04 | M2-S07 with expiry dates on the first and last dates
WITH customer AS (
 SELECT 9001 customer_id, 'Test A' customer_name, NULL phone_number, 'TEST1' passport_number, DATE '2027-01-01' passport_expiry_date FROM dual
 UNION ALL SELECT 9002, 'Test B', NULL, 'TEST2', DATE '2027-12-31' + 0.5 FROM dual
)
SELECT customer_id, customer_name, phone_number, passport_number, passport_expiry_date
FROM customer
WHERE passport_expiry_date BETWEEN DATE '2027-01-01' AND DATE '2027-12-31'
ORDER BY passport_expiry_date;

-- M3-E05 | M2-V01 retains a departure with only a cancelled booking
SELECT departure_id, seats_booked, seats_left
FROM vw_departure_seats
WHERE departure_id = 1002;

-- M3-E06 | M2-N02 relies on a mandatory passenger customer ID
SELECT table_name, column_name, nullable
FROM user_tab_columns
WHERE table_name = 'BOOKING_PASSENGER'
  AND column_name = 'CUSTOMER_ID';
