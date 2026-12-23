-- Best Holiday | WIA2001 Assignment 2 | Member 3 | Daniel Goh Zhi Qian
-- Run after 01_ddl_create.sql and 03_dml_insert.sql in the same APEX schema.

-- M3-J01 | Booking tracking | Match each booking to its lead customer and show its status.
SELECT b.booking_id, c.customer_name, b.booking_date, b.booking_status
FROM booking b
INNER JOIN customer c ON c.customer_id = b.customer_id
ORDER BY b.booking_id;

-- M3-J02 | Departure tracking | Identify the tour package and travel date for each booking.
SELECT b.booking_id, p.package_name, p.destination, d.departure_date
FROM booking b
INNER JOIN departure d ON d.departure_id = b.departure_id
INNER JOIN tour_package p ON p.package_id = d.package_id
ORDER BY d.departure_date, b.booking_id;

-- M3-J03 | Passenger and room tracking | Produce a traveller list with the room and agreed price.
SELECT bp.booking_id, c.customer_id, c.customer_name, r.room_type_name,
       bp.price_at_booking
FROM booking_passenger bp
INNER JOIN customer c ON c.customer_id = bp.customer_id
INNER JOIN room_type r ON r.room_type_id = bp.room_type_id
ORDER BY bp.booking_id, c.customer_id;

-- M3-J04 | Customer follow-up | Find customers who have never been the lead customer on a booking.
SELECT c.customer_id, c.customer_name
FROM customer c
LEFT OUTER JOIN booking b ON b.customer_id = c.customer_id
WHERE b.booking_id IS NULL
ORDER BY c.customer_id;

-- M3-J05 | Staff accountability | Show which staff member handled each booking.
SELECT b.booking_id, s.staff_name, b.booking_status
FROM booking b
INNER JOIN staff s ON s.staff_id = b.staff_id
ORDER BY b.booking_id;

-- M3-J06 | Payment tracking | List each recorded payment with its booking and status.
SELECT b.booking_id, p.payment_id, p.receipt_number, p.payment_type,
       p.payment_amount, p.payment_status
FROM booking b
INNER JOIN payment p ON p.booking_id = b.booking_id
ORDER BY b.booking_id, p.payment_id;

-- M3-A01 | Customer activity report | Count bookings per lead customer, including zero.
SELECT c.customer_id, c.customer_name, COUNT(b.booking_id) AS total_bookings
FROM customer c
LEFT OUTER JOIN booking b ON b.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name
ORDER BY total_bookings DESC, c.customer_id;

-- M3-A02 | Package sales receipts report | Sum confirmed payments by package for management.
-- LIVE DEMO (SQL 3). Gross receipts include confirmed deposits and instalments before refunds.
SELECT p.package_id, p.package_name,
       COUNT(pay.payment_id) AS confirmed_payments,
       COALESCE(SUM(pay.payment_amount), 0) AS gross_receipts
FROM tour_package p
LEFT OUTER JOIN departure d ON d.package_id = p.package_id
LEFT OUTER JOIN booking b ON b.departure_id = d.departure_id
LEFT OUTER JOIN payment pay ON pay.booking_id = b.booking_id
                            AND pay.payment_status = 'CONFIRMED'
GROUP BY p.package_id, p.package_name
ORDER BY gross_receipts DESC, p.package_id;

-- M3-A03 | Package pricing report | Calculate the average listed departure price by package.
SELECT p.package_id, p.package_name, COUNT(d.departure_id) AS departure_count,
       ROUND(AVG(d.package_price), 2) AS avg_departure_price
FROM tour_package p
INNER JOIN departure d ON d.package_id = p.package_id
GROUP BY p.package_id, p.package_name
ORDER BY avg_departure_price DESC, p.package_id;

-- M3-A04 | Room pricing report | Show the range of actual per-passenger prices by room type.
SELECT r.room_type_id, r.room_type_name,
       MIN(bp.price_at_booking) AS lowest_booked_price,
       MAX(bp.price_at_booking) AS highest_booked_price
FROM room_type r
INNER JOIN booking_passenger bp ON bp.room_type_id = r.room_type_id
GROUP BY r.room_type_id, r.room_type_name
ORDER BY r.room_type_id;

-- M3-A05 | Repeat customer report | Find lead customers with at least two confirmed or completed bookings.
SELECT c.customer_id, c.customer_name, COUNT(b.booking_id) AS successful_bookings
FROM customer c
INNER JOIN booking b ON b.customer_id = c.customer_id
WHERE b.booking_status IN ('CONFIRMED', 'COMPLETED')
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(b.booking_id) >= 2
ORDER BY successful_bookings DESC, c.customer_id;
