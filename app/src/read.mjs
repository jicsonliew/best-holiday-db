import { query } from './db.mjs';

export async function findStaff(username, staffId = null) {
  const rows = await query(`
    select staff_id, staff_name, username, access_level${staffId === null ? ', password_hash' : ''}
      from best_holiday.bh_app_staff
     where username = :username${staffId === null ? '' : ' and staff_id = :staffId'}`,
  staffId === null ? { username } : { username, staffId });
  return rows[0];
}

export function listDepartures({ packageId = null, term = null } = {}) {
  return query(`
    select d.departure_id, d.package_name, t.destination, to_char(d.departure_date,'YYYY-MM-DD') departure_on,
           to_char(s.return_date,'YYYY-MM-DD') return_on, s.package_price, s.package_id,
           s.minimum_group_size, s.tour_leader_min_size, d.departure_status, d.maximum_capacity,
           d.reserved_seats, d.confirmed_passengers, d.remaining_seats, d.group_minimum_met, d.leader_required, d.tour_leader_id
      from best_holiday.bh_departure_occupancy d
      join best_holiday.bh_app_schedule s on s.departure_id = d.departure_id
      join best_holiday.bh_app_tours t on t.package_id = s.package_id
     where (:packageId is null or s.package_id = :packageId)
       and (:term is null or instr(upper(d.package_name),upper(:term)) > 0
           or instr(upper(t.destination),upper(:term)) > 0 or to_char(d.departure_id,'TM9') = ltrim(:term,'#')
           or to_char(d.departure_date,'YYYY-MM-DD') = :term)
     order by d.departure_date, d.departure_id`, { packageId, term });
}

const bookingColumns = `b.booking_id, b.customer_id, b.departure_id, b.booking_status,
  to_char(b.booking_date,'YYYY-MM-DD') booked_on, b.passenger_count, b.booked_amount,
  b.invoice_no, b.invoice_total, b.first_deposit, b.confirmed_paid, b.outstanding_balance,
  l.customer_name, d.package_name, d.departure_status, d.group_minimum_met, to_char(d.departure_date,'YYYY-MM-DD') departure_on`;
const bookingJoin = `from best_holiday.bh_booking_balances b
  join best_holiday.bh_app_leads l on l.booking_id = b.booking_id
  join best_holiday.bh_departure_occupancy d on d.departure_id = b.departure_id`;

export function listBookings(status, term = null) {
  return query(`select ${bookingColumns} ${bookingJoin}
    where (:status is null or b.booking_status = :status)
      and (:term is null or to_char(b.booking_id,'TM9') = ltrim(:term,'#')
        or (substr(:term,1,1) <> '#' and (
          instr(upper(l.customer_name),upper(:term)) > 0
          or to_char(b.customer_id,'TM9') = :term or to_char(b.departure_id,'TM9') = :term
          or instr(upper(d.package_name),upper(:term)) > 0
          or to_char(d.departure_date,'YYYY-MM-DD') = :term
          or exists (select 1 from best_holiday.bh_app_passengers p
            where p.booking_id = b.booking_id and
              (instr(upper(p.customer_name),upper(:term)) > 0 or to_char(p.customer_id,'TM9') = :term)))))
    order by b.booking_date desc, b.booking_id desc`, { status, term });
}

export function findBooking(bookingId) {
  return query(`select ${bookingColumns} ${bookingJoin} where b.booking_id = :bookingId`, { bookingId });
}

export function listRooms() {
  return query(`select room_type_id, room_type_name, extra_charge
    from best_holiday.bh_app_rooms order by room_type_id`);
}

export function listPassengers(bookingId) {
  return query(`select customer_id, customer_name, room_type_name, price_at_booking, policy_no, insurance_verified
    from best_holiday.bh_app_passengers where booking_id = :bookingId order by customer_id`, { bookingId });
}

export function listPayments(bookingId) {
  return query(`select payment_id, receipt_number, to_char(payment_date,'YYYY-MM-DD') paid_on,
           payment_type, payment_amount, payment_method, payment_context, payment_status
    from best_holiday.bh_app_payments where booking_id = :bookingId order by payment_date, payment_id`, { bookingId });
}

export function listTours(term = null) {
  return query(`select * from best_holiday.bh_app_tours
    where (:term is null or instr(upper(package_name),upper(:term)) > 0 or instr(upper(destination),upper(:term)) > 0)
    order by package_name, package_id`, { term });
}

export function customerBookings(customerId) {
  return query(`select ${bookingColumns} ${bookingJoin}
    where b.customer_id = :customerId or exists (select 1 from best_holiday.bh_app_passengers p
      where p.booking_id = b.booking_id and p.customer_id = :customerId)
    order by b.booking_date desc, b.booking_id desc`, { customerId });
}

export function listFlights() {
  return query(`select departure_id, flight_id, flight_leg, flight_no,
    to_char(depart_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') depart_at,
    to_char(arrive_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') arrive_at
    from best_holiday.bh_app_flights order by depart_datetime`);
}

export function listAgents() {
  return query('select agent_id, agent_name from best_holiday.bh_app_agents order by agent_name');
}
