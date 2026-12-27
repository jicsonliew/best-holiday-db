# Best Holiday · Member 3 cross-testing

**Reviewer:** Joyce Wong Tze Eng (Member 2)  
**Script:** `05_queries_join_aggregate.sql` from GitHub (member-3-query-handoff/01_Scripts)  
**Environment:** Oracle APEX SQL Commands, with Member 1’s original sample data

All 11 statements passed on the sample data, and the 1 edge case passed. Each result was compared with the sample data by hand.

| Test ID | What is tested | SQL used | Expected | Actual in Oracle APEX | Result | Screenshot |
| --- | --- | --- | --- | --- | --- | --- |
| T-J01 | Every booking matched to its lead customer | M3-J01 | 11 rows, one per booking (1000 to 1010) | 11 rows, bookings 1000 to 1010, none missing or repeated | Pass | [T-J01](Screenshots/T-J01.png) |
| T-J02 | Each booking with its package, destination and travel date | M3-J02 | 11 rows by departure date; 1009 and 1010 (Taiwan, 20 Dec 2026) first, 1004, 1005 and 1008 (Japan, 1 Apr 2027) last | As expected | Pass | [T-J02](Screenshots/T-J02.png) |
| T-J03 | Traveller list with room type and agreed price | M3-J03 | 13 rows, one per traveller; booking 1001 has 3 travellers | 13 rows; booking 1001 has Tan Siew Ling, Lim Siew Ling and Ng Hui Yin | Pass | [T-J03-query](Screenshots/T-J03-query.png), [T-J03-result](Screenshots/T-J03-result.png) |
| T-J04 | LEFT OUTER JOIN finds customers with no booking | M3-J04 | 1 row: customer 1008, Wong Kar Kee | 1 row: 1008, Wong Kar Kee | Pass | [T-J04](Screenshots/T-J04.png) |
| T-J05 | Staff member who handled each booking | M3-J05 | 11 rows; 1003 Lau Jing Ying, 1004 and 1005 Joyce Wong, 1006 and 1007 Tan Mei Ling | As expected | Pass | [T-J05](Screenshots/T-J05.png) |
| T-J06 | Payments with their booking and status | M3-J06 | 13 rows; booking 1003 payment VOID, 1002 and 1008 PENDING; booking 1006 not listed (no payment) | 13 rows as expected | Pass | [T-J06-query](Screenshots/T-J06-query.png), [T-J06-result](Screenshots/T-J06-result.png) |
| T-A01 | Booking count per customer, including zero | M3-A01 | 10 rows; 1000 and 1001 have 2, Wong Kar Kee has 0 (last) | As expected | Pass | [T-A01](Screenshots/T-A01.png) |
| T-A02 | Confirmed receipts per package | M3-A02 | China 4 payments RM 5,688; Taiwan 4, RM 5,376; Japan 2, RM 4,000; Korea 0; Vietnam 0 | As expected | Pass | [T-A02](Screenshots/T-A02.png) |
| T-A03 | Average departure price per package | M3-A03 | Japan 6888; Korea 4288; China 3788 (2 departures); Taiwan 2688; Vietnam 2388 | As expected | Pass | [T-A03](Screenshots/T-A03.png) |
| T-A04 | Lowest and highest booked price per room type | M3-A04 | Twin 2688 to 6888; Double 2688 to 6888; Triple 4038 to 7038; Single 4888 to 4888 | As expected | Pass | [T-A04](Screenshots/T-A04.png) |
| T-A05 | HAVING: customers with at least 2 confirmed or completed bookings | M3-A05 | 1 row: Lim Ah Chong (1000) with 2 | 1 row: Lim Ah Chong, 2; Tan Siew Ling excluded (one booking is PENDING) | Pass | [T-A05](Screenshots/T-A05.png) |
| T-A05-E | Edge case: no customer meets the HAVING condition | M3-A05 with HAVING >= 5 (Edge_Cases.sql) | 0 rows ("no data found") and no error | "no data found", no error | Pass | [T-A05-E](Screenshots/T-A05-E.png) |
