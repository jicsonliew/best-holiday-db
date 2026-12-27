-- Best Holiday Sdn Bhd | WIA2001 Assignment 2 | Member 2 | Joyce Wong Tze Eng
-- 06_queries_nested_search.sql : Search queries and nested queries (SELECT only, plus 2 optional views)
-- Run AFTER 01_ddl_create.sql and 03_dml_insert.sql in the same schema.
-- Oracle APEX: open SQL Workshop > SQL Commands and run ONE statement at a time for screenshots
-- (select the statement, then press Run). Do not use "Run" on the whole file in SQL Commands.

-- =====================================================================
-- PART A: SEARCH QUERIES (LIKE, BETWEEN, AND / OR, ORDER BY)
-- Date ranges use TRUNC() so a row with a time on the last day (for example noon on 31 March) is still included.
-- =====================================================================

-- M2-S01 | Customer registration | Find customers whose name starts with "Lim" (staff then check the IC number to tell similar names apart).
SELECT customer_id, customer_name, ic_number, phone_number
FROM customer
WHERE customer_name LIKE 'Lim%'
ORDER BY customer_name;

-- M2-S02 | Tour enquiries | Find a package by keyword anywhere in its name, ignoring upper or lower case.
SELECT package_id, package_name, destination, hotel_name
FROM tour_package
WHERE UPPER(package_name) LIKE UPPER('%japan%')
ORDER BY package_name;

-- M2-S03 | Departure planning | List departures leaving between 1 January and 31 March 2027 (whole last day included), earliest first.
SELECT d.departure_id, p.package_name, d.departure_date, d.package_price, d.departure_status
FROM departure d
INNER JOIN tour_package p ON p.package_id = d.package_id
WHERE TRUNC(d.departure_date) BETWEEN DATE '2027-01-01' AND DATE '2027-03-31'
ORDER BY d.departure_date;

-- M2-S04 | Tour enquiries | Find OPEN departures priced at RM 4,500 or less that go to China or South Korea, cheapest first.
SELECT d.departure_id, p.package_name, p.destination, d.departure_date, d.package_price
FROM departure d
INNER JOIN tour_package p ON p.package_id = d.package_id
WHERE d.departure_status = 'OPEN'
  AND d.package_price <= 4500
  AND (p.destination = 'China' OR p.destination = 'South Korea')
ORDER BY d.package_price;

-- M2-S05 | Booking follow-up | Find PENDING bookings made in November 2026 (whole last day included) so staff can chase the customer.
SELECT b.booking_id, c.customer_name, c.phone_number, b.booking_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
WHERE b.booking_status = 'PENDING'
  AND TRUNC(b.booking_date) BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
ORDER BY b.booking_date;

-- M2-S06 | Payment tracking | Find payments of RM 500 or more that are still PENDING or FAILED, oldest first.
SELECT payment_id, booking_id, receipt_number, payment_date, payment_amount, payment_method, payment_status
FROM payment
WHERE (payment_status = 'PENDING' OR payment_status = 'FAILED')
  AND payment_amount >= 500
ORDER BY payment_date;

-- M2-S07 | Customer registration | Find customers whose passport expires during 2027 (whole last day included) so staff can remind them before they travel.
SELECT customer_id, customer_name, phone_number, passport_number, passport_expiry_date
FROM customer
WHERE TRUNC(passport_expiry_date) BETWEEN DATE '2027-01-01' AND DATE '2027-12-31'
ORDER BY passport_expiry_date;

-- =====================================================================
-- PART B: NESTED QUERIES (IN, NOT IN, EXISTS, NOT EXISTS, scalar, correlated)
-- =====================================================================

-- M2-N01 | Customer follow-up | IN (two levels): list lead customers who booked a departure that is already CONFIRMED.
SELECT customer_id, customer_name, phone_number
FROM customer
WHERE customer_id IN (SELECT b.customer_id
                      FROM booking b
                      WHERE b.departure_id IN (SELECT d.departure_id
                                               FROM departure d
                                               WHERE d.departure_status = 'CONFIRMED'))
ORDER BY customer_id;

-- M2-N02 | Customer follow-up | NOT IN: find registered customers who are not a passenger on any booking.
-- (booking_passenger.customer_id is NOT NULL, so NOT IN is safe here.)
SELECT customer_id, customer_name, phone_number
FROM customer
WHERE customer_id NOT IN (SELECT bp.customer_id FROM booking_passenger bp)
ORDER BY customer_id;

-- M2-N03 | Invoice tracking | NOT EXISTS: find CONFIRMED or COMPLETED bookings that do not have an invoice yet.
-- LIVE DEMO BACKUP (SQL 4). Answers: "Which bookings still need an invoice?"
SELECT b.booking_id, c.customer_name, b.booking_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
WHERE b.booking_status IN ('CONFIRMED', 'COMPLETED')
  AND NOT EXISTS (SELECT 1 FROM invoice i WHERE i.booking_id = b.booking_id)
ORDER BY b.booking_id;

-- M2-N04 | Insurance verification | EXISTS: find bookings that have at least one traveller whose insurance is not yet verified.
SELECT b.booking_id, c.customer_name, d.departure_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
INNER JOIN departure d ON d.departure_id = b.departure_id
WHERE EXISTS (SELECT 1
              FROM insurance i
              WHERE i.booking_id = b.booking_id
                AND i.insurance_verified = 'N')
ORDER BY d.departure_date;

-- M2-N05 | Package pricing | Scalar subquery: find departures priced above the average departure price.
-- LIVE DEMO (SQL 4). Inner query = average price of all departures. Outer query = departures above it.
SELECT d.departure_id, p.package_name, d.departure_date, d.package_price
FROM departure d
INNER JOIN tour_package p ON p.package_id = d.package_id
WHERE d.package_price > (SELECT AVG(package_price) FROM departure)
ORDER BY d.package_price DESC;

-- M2-N06 | Room pricing | Correlated subquery: find passengers whose agreed price is above the average price for their own room type.
SELECT bp.booking_id, c.customer_name, r.room_type_name, bp.price_at_booking
FROM booking_passenger bp
INNER JOIN customer c ON c.customer_id = bp.customer_id
INNER JOIN room_type r ON r.room_type_id = bp.room_type_id
WHERE bp.price_at_booking > (SELECT AVG(bp2.price_at_booking)
                             FROM booking_passenger bp2
                             WHERE bp2.room_type_id = bp.room_type_id)
ORDER BY r.room_type_name, bp.booking_id;

-- M2-N07 | Staff accountability | IN: find the staff who handled a CANCELLED booking.
SELECT staff_id, staff_name, username
FROM staff
WHERE staff_id IN (SELECT b.staff_id FROM booking b WHERE b.booking_status = 'CANCELLED')
ORDER BY staff_id;

-- =====================================================================
-- PART C (OPTIONAL): VIEWS FOR REPORTS PEOPLE USE OFTEN
-- Seats left is calculated here, not stored in a table (business rule: derived values are not stored).
-- =====================================================================

-- M2-V01 | Departure planning | View: seats booked and seats left for every departure (cancelled bookings do not hold seats).
CREATE OR REPLACE VIEW vw_departure_seats AS
SELECT d.departure_id, p.package_name, d.departure_date, d.departure_status,
       d.maximum_capacity,
       COUNT(bp.customer_id) AS seats_booked,
       d.maximum_capacity - COUNT(bp.customer_id) AS seats_left
FROM departure d
INNER JOIN tour_package p ON p.package_id = d.package_id
LEFT OUTER JOIN booking b ON b.departure_id = d.departure_id
                         AND b.booking_status <> 'CANCELLED'
LEFT OUTER JOIN booking_passenger bp ON bp.booking_id = b.booking_id
GROUP BY d.departure_id, p.package_name, d.departure_date, d.departure_status, d.maximum_capacity;

-- M2-V01T | Departure planning | Use the view: departures that already have bookings, fewest seats left first.
SELECT departure_id, package_name, departure_date, seats_booked, seats_left
FROM vw_departure_seats
WHERE seats_booked > 0
ORDER BY seats_left;

-- M2-V02 | Payment tracking | View: bookings that have no CONFIRMED payment yet and are not cancelled (for the accounts team).
CREATE OR REPLACE VIEW vw_unpaid_bookings AS
SELECT b.booking_id, c.customer_name, c.phone_number, b.booking_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
WHERE b.booking_status <> 'CANCELLED'
  AND NOT EXISTS (SELECT 1
                  FROM payment p
                  WHERE p.booking_id = b.booking_id
                    AND p.payment_status = 'CONFIRMED');

-- M2-V02T | Payment tracking | Use the view: list the unpaid bookings, oldest first.
SELECT booking_id, customer_name, phone_number, booking_date, booking_status
FROM vw_unpaid_bookings
ORDER BY booking_date;
