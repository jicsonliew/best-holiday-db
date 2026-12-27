# Best Holiday · Member 2 cross-testing

**Reviewer:** Daniel Goh Zhi Qian (Member 3)

**Script:** `06_queries_nested_search.sql` from GitHub commit `6882cfe`

**Environment:** Oracle APEX SQL Commands, schema `WKSP_BESTHOLIDAY`, with Member 1’s original sample data

All 18 statements passed on the sample data. Three of six additional checks passed. The other three show the same date-range issue in M2-S03, M2-S05 and M2-S07. Oracle executed all 24 checks successfully. Pass and fail below refer to whether the output met the test expectation.

Expected results were checked against the seed rows and relationships. Date boundary tests used inline fixtures so they could include times without inserting test rows into the schema.

| Test ID | What is tested | SQL used | Expected | Actual in Oracle APEX | Result | Screenshot |
| --- | --- | --- | --- | --- | --- | --- |
| M3-X01 | Customer names starting with Lim | M2-S01 | Customer IDs 1000, 1002, in name order | 1000, 1002 | Pass | [M2-S01](Screenshots/M2-S01.jpg) |
| M3-X02 | Case-insensitive Japan package search | M2-S02 | Package 1002, Japan Sakura Highlights 8D | 1002, Japan Sakura Highlights 8D | Pass | [M2-S02](Screenshots/M2-S02.jpg) |
| M3-X03 | Departures in Jan–Mar 2027 | M2-S03 | Departure IDs 1002, 1000, 1001 in travel-date order | 1002, 1000, 1001 | Pass | [M2-S03](Screenshots/M2-S03.jpg) |
| M3-X04 | Open China or South Korea departures at RM 4,500 or less | M2-S04 | 1000 at RM 3,888, then 1002 at RM 4,288 | 1000 at RM 3,888, then 1002 at RM 4,288 | Pass | [M2-S04](Screenshots/M2-S04.jpg) |
| M3-X05 | November 2026 pending bookings | M2-S05 | 1002 (15 Nov), 1006 (28 Nov) | 1002 (15 Nov), 1006 (28 Nov) | Pass | [M2-S05](Screenshots/M2-S05.jpg) |
| M3-X06 | Pending or failed payments of at least RM 500 | M2-S06 | Payment 1003 at RM 500 and 1008 at RM 800, both pending | 1003 at RM 500 and 1008 at RM 800, both pending | Pass | [M2-S06](Screenshots/M2-S06.jpg) |
| M3-X07 | Passports expiring in 2027 | M2-S07 | 1003 (8 Jun), then 1007 (12 Aug) | 1003 (8 Jun), then 1007 (12 Aug) | Pass | [M2-S07](Screenshots/M2-S07.jpg) |
| M3-X08 | Lead customers on confirmed departures | M2-N01 | Customers 1000, 1001, 1005, 1006, 1007, 1009 from departures 1001 and 1003 | 1000, 1001, 1005, 1006, 1007, 1009 | Pass | [M2-N01](Screenshots/M2-N01.jpg) |
| M3-X09 | Customers absent from the passenger list | M2-N02 | Customer 1008 only | 1008, Wong Kar Kee | Pass | [M2-N02](Screenshots/M2-N02.jpg) |
| M3-X10 | Confirmed or completed bookings without an invoice | M2-N03 | Booking 1007 only | 1007, confirmed | Pass | [M2-N03](Screenshots/M2-N03.jpg) |
| M3-X11 | Bookings with unverified insurance | M2-N04 | Booking 1005 only | 1005, confirmed | Pass | [M2-N04](Screenshots/M2-N04.jpg) |
| M3-X12 | Departure prices above the seed average of RM 3,971.33 | M2-N05 | 1003 at RM 6,888, then 1002 at RM 4,288 | 1003 at RM 6,888, then 1002 at RM 4,288 | Pass | [M2-N05](Screenshots/M2-N05.jpg) |
| M3-X13 | Passenger prices above their own room-type average | M2-N06 | Double 1005 at RM 6,888, Triple 1008 at RM 7,038, Twin 1004 at RM 6,888 | Same three booking and room-type combinations and prices | Pass | [M2-N06](Screenshots/M2-N06.jpg) |
| M3-X14 | Staff who handled a cancelled booking | M2-N07 | Staff 1000, handler of cancelled booking 1003 | 1000, Lau Jing Ying | Pass | [M2-N07](Screenshots/M2-N07.jpg) |
| M3-X15 | Seat availability view creation | M2-V01 | `VW_DEPARTURE_SEATS` creates successfully | APEX reported “View created.” | Pass | [M2-V01](Screenshots/M2-V01.jpg) |
| M3-X16 | Active seat counts and remaining seats, ordered by seats left | M2-V01T | Departure IDs and booked/left counts: 1001 (6/18), 1005 (2/20), 1003 (3/21), 1000 (1/23) | 1001 (6/18), 1005 (2/20), 1003 (3/21), 1000 (1/23) | Pass | [M2-V01T](Screenshots/M2-V01T.jpg) |
| M3-X17 | Unpaid bookings view creation | M2-V02 | `VW_UNPAID_BOOKINGS` creates successfully | APEX reported “View created.” | Pass | [M2-V02](Screenshots/M2-V02.jpg) |
| M3-X18 | Non-cancelled bookings without confirmed payments | M2-V02T | Bookings 1002, 1006, 1008, oldest first | 1002, 1006, 1008 | Pass | [M2-V02T](Screenshots/M2-V02T.jpg) |
| M3-E01 | Package keyword with no matches | M2-S02 variant in Edge_Cases.sql | Zero matches for Atlantis | APEX reported “no data found” | Pass | [M3-E01](Screenshots/M3-E01.jpg) |
| M3-E02 | Departure at noon on 31 Mar 2027 | M2-S03 with inline fixture | Both 9001 (1 Jan 00:00) and 9002 (31 Mar 12:00) | Only 9001 | **Fail** | [M3-E02](Screenshots/M3-E02.jpg) |
| M3-E03 | Pending booking at noon on 30 Nov 2026 | M2-S05 with inline fixture | Both 9001 (1 Nov 00:00) and 9002 (30 Nov 12:00) | Only 9001 | **Fail** | [M3-E03](Screenshots/M3-E03.jpg) |
| M3-E04 | Passport expiry at noon on 31 Dec 2027 | M2-S07 with inline fixture | Both 9001 (1 Jan 00:00) and 9002 (31 Dec 12:00) | Only 9001 | **Fail** | [M3-E04](Screenshots/M3-E04.jpg) |
| M3-E05 | Departure with only a cancelled booking | M2-V01 check in Edge_Cases.sql | 1002 remains visible with 0 booked and 22 left | 1002, 0 booked, 22 left | Pass | [M3-E05](Screenshots/M3-E05.jpg) |
| M3-E06 | NULL risk in the M2-N02 `NOT IN` subquery | Column metadata check in Edge_Cases.sql | `BOOKING_PASSENGER.CUSTOMER_ID` is mandatory | Oracle returned `NULLABLE = N` | Pass | [M3-E06](Screenshots/M3-E06.jpg) |

## Finding for Member 2

The date filters use `BETWEEN` with an upper-bound date literal. The literal represents midnight at the start of the last day, so times after midnight on that day are excluded. The sample data stores dates at midnight, which explains why all three original queries passed on the seed. To include the whole day, use an inclusive start and an exclusive upper bound at midnight on the following day. The upper bounds would be `DATE '2027-04-01'`, `DATE '2026-12-01'` and `DATE '2028-01-01'` respectively. The three failures are ready for Member 2 to review and retest after a fix.
