import { executeOperation, numberOut, query, searchCustomers } from './db.mjs';
import { choice, date, id, money, PublicError, text } from './inputs.mjs';
import { customerBookings, listTours } from './read.mjs';

const sales = ['SALES', 'MANAGER'];
const tours = ['SALES', 'OPERATIONS', 'MANAGER'];
const operations = ['OPERATIONS', 'MANAGER'];
const manager = ['MANAGER'];
const optional = { optional: true };

export function configureStaff(app, { render, permitted, flash }) {
  app.get('/customers/:customer', permitted(sales), async (req, res) => {
    const customerId = id(req.params.customer, 'customer');
    const [matches, bookings] = await Promise.all([
      searchCustomers(req.staff.staff_id, String(customerId)), customerBookings(customerId),
    ]);
    const customer = matches.find((item) => item.customer_id === customerId);
    if (!customer) throw new PublicError(404, 'This customer was not found.');
    const expiry = new Intl.DateTimeFormat('sv-SE').format(customer.passport_expiry_date);
    render(res, 'customer-detail', customer.customer_name, { customer, expiry, bookings });
  });

  app.post('/customers/:customer', permitted(sales), async (req, res) => {
    const customer = id(req.params.customer, 'customer');
    await executeOperation(`begin best_holiday.bh_staff_maintenance.update_customer(
      :staff,:customer,:name,:passport,to_date(:expiry,'FXYYYY-MM-DD'),:ic,:phone); end;`, {
      staff: req.staff.staff_id, customer, name: text(req.body.name, 'the customer name', 120),
      passport: text(req.body.passport, 'a passport number', 30),
      expiry: date(req.body.expiry, 'passport expiry date'),
      ic: text(req.body.ic, 'an IC number', 30, optional), phone: text(req.body.phone, 'a phone number', 30, optional),
    });
    flash(req, res, `/customers/${customer}`, 'Customer details updated.');
  });

  app.get('/tours', async (req, res) => {
    const term = text(req.query.q, 'a package or destination', 120, optional);
    render(res, 'tours', 'Tour packages', { packages: await listTours(term), term });
  });

  app.post(['/tours', '/tours/:package'], permitted(tours), async (req, res) => {
    const packageId = req.params.package ? id(req.params.package, 'package') : null;
    const result = await executeOperation(`begin best_holiday.bh_staff_maintenance.save_package(
      :staff,:packageId,:name,:destination,:itinerary,:hotel,:meals,:air,:admission,:result); end;`, {
      staff: req.staff.staff_id, packageId, name: text(req.body.name, 'a package name', 120),
      destination: text(req.body.destination, 'a destination', 120), itinerary: text(req.body.itinerary, 'an itinerary', 2000, optional),
      hotel: text(req.body.hotel, 'a hotel name', 120, optional), meals: text(req.body.meals, 'the included meals', 200, optional),
      air: choice(req.body.air, ['Y','N'], 'air ticket inclusion'), admission: choice(req.body.admission, ['Y','N'], 'admission inclusion'),
      result: numberOut,
    });
    flash(req, res, `/tours?updated=${result.result}#package-${result.result}`, packageId ? 'Tour package updated.' : 'Tour package created.');
  });

  app.post(['/departures/schedule', '/departures/:departure/schedule'], permitted(operations), async (req, res) => {
    const departure = req.params.departure ? id(req.params.departure, 'departure') : null;
    if (!departure && req.staff.access_level !== 'MANAGER') {
      throw new PublicError(403, 'Only a manager can set the price for a new departure.');
    }
    const result = await executeOperation(`begin best_holiday.bh_staff_maintenance.save_departure(
      :staff,:departure,:packageId,to_date(:leaves,'FXYYYY-MM-DD'),to_date(:returns,'FXYYYY-MM-DD'),
      :capacity,:price,:result); end;`, {
      staff: req.staff.staff_id, departure, packageId: departure ? null : id(req.body.package, 'package'),
      leaves: date(req.body.leaves, 'departure date'), returns: date(req.body.returns, 'return date'),
      capacity: id(req.body.capacity, 'seat capacity', 9999), price: departure ? null : money(req.body.price, 'departure price'),
      result: numberOut,
    });
    flash(req, res, `/departures?updated=${result.result}#departure-${result.result}`, departure ? 'Departure schedule updated.' : 'Departure scheduled.');
  });

  app.post(['/departures/:departure/flights', '/departures/:departure/flights/:flight'], permitted(operations), async (req, res) => {
    const departure = id(req.params.departure, 'departure');
    const flight = req.params.flight ? id(req.params.flight, 'flight') : null;
    function flightTime(value, label) {
      if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2} \d{2}:\d{2} [+-]\d{2}:\d{2}$/.test(value)
          || Number.isNaN(Date.parse(value.slice(0, 10) + 'T' + value.slice(11, 16) + value.slice(17)))) {
        throw new PublicError(422, `Enter ${label} as YYYY-MM-DD HH:MM +08:00, with the local timezone offset.`);
      }
      date(value.slice(0, 10), label);
      return value;
    }
    await executeOperation(`begin best_holiday.bh_staff_maintenance.save_flight(
      :staff,:departure,:flight,:leg,:reference,to_timestamp_tz(:leaves,'YYYY-MM-DD HH24:MI TZH:TZM'),
      to_timestamp_tz(:arrives,'YYYY-MM-DD HH24:MI TZH:TZM')); end;`, {
      staff: req.staff.staff_id, departure, flight, leg: choice(req.body.leg, ['OUTBOUND','RETURN'], 'flight leg'),
      reference: text(req.body.reference, 'a flight number', 16),
      leaves: flightTime(req.body.leaves, 'flight departure'), arrives: flightTime(req.body.arrives, 'flight arrival'),
    });
    flash(req, res, `/departures?updated=${departure}#departure-${departure}`, flight ? 'Flight leg updated.' : 'Flight leg added.');
  });

  app.get('/staff', permitted(manager), async (_req, res) => {
    const [directory, departments, roles] = await Promise.all([
      query('select * from best_holiday.bh_app_staff_directory order by staff_name'),
      query('select * from best_holiday.bh_app_departments order by department_name'),
      query('select * from best_holiday.bh_app_roles order by role_name'),
    ]);
    render(res, 'staff', 'Staff directory', { directory, departments, roles });
  });

  app.post('/staff/:staff', permitted(manager), async (req, res) => {
    await executeOperation('begin best_holiday.bh_staff_maintenance.update_staff(:actor,:staff,:name,:department,:role); end;', {
      actor: req.staff.staff_id, staff: id(req.params.staff, 'staff member'), name: text(req.body.name, 'the staff name', 120),
      department: id(req.body.department, 'department'), role: id(req.body.role, 'staff role'),
    });
    flash(req, res, '/staff', 'Staff directory and access role updated.');
  });

  app.get('/audit', permitted(manager), async (req, res) => {
    const term = text(req.query.q, 'a staff name, record or table', 128, optional);
    const history = await query(`select audit_id, staff_name, table_name, record_id, column_name, action_type,
      old_value, new_value, to_char(action_datetime at time zone 'Asia/Kuala_Lumpur','YYYY-MM-DD HH24:MI:SS') occurred_at
      from best_holiday.bh_app_audit
      where (:term is null or instr(upper(staff_name),upper(:term)) > 0
        or record_id = :term or upper(table_name) = upper(:term))
      order by action_datetime desc, audit_id desc fetch first 100 rows only`, { term });
    render(res, 'audit', 'Audit history', { term, history });
  });

  app.post('/bookings/:booking/passengers/remove', permitted(sales), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation('begin best_holiday.bh_staff_maintenance.remove_passenger(:staff,:booking,:customer); end;', {
      staff: req.staff.staff_id, booking, customer: id(req.body.customer, 'booking passenger'),
    });
    flash(req, res, `/bookings/${booking}`, 'Passenger removed and seat released.');
  });
}
