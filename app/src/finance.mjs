import { executeOperation, numberOut, query } from './db.mjs';
import { listDepartures, listPayments } from './read.mjs';
import { choice, date, id, money, PublicError, text } from './inputs.mjs';

const accounts = ['ACCOUNTS', 'MANAGER'];
const invoicing = ['SALES', ...accounts];
const operations = ['OPERATIONS', 'MANAGER'];
const manager = ['MANAGER'];

const invoiceHeaders = `select invoice_no, booking_id, customer_name, passport_number,
    to_char(passport_expiry_date,'YYYY-MM-DD') passport_expires,
    to_char(issue_date,'YYYY-MM-DD') issued_on,
    to_char(departure_date,'YYYY-MM-DD') departure_on, to_char(return_date,'YYYY-MM-DD') return_on,
    terms_version, package_name, departure_id, invoice_total, first_deposit, confirmed_paid, outstanding_balance
  from best_holiday.bh_invoice_details`;

const cancellations = `select cancellation_id, booking_id, departure_id, policy_id,
    to_char(cancellation_date,'YYYY-MM-DD') cancelled_on,
    cancellation_charge, refundable_amount, refund_id, to_char(refund_date,'YYYY-MM-DD') refunded_on,
    refund_amount, refund_letter_no, remaining_refundable_amount
  from best_holiday.bh_cancellation_summary`;

const plan = `select booking_id, approved_by, to_char(approval_date,'YYYY-MM-DD') approved_on,
    to_char(first_instalment_due_date,'YYYY-MM-DD') first_due,
    number_of_instalments, agreed_plan_amount from best_holiday.bh_app_plans`;

export function listLeaders() {
  return query(`select staff_id, staff_name from best_holiday.bh_app_staff
    where access_level in ('OPERATIONS','MANAGER') order by staff_name`);
}

export async function loadOperations(bookingId, readFamily) {
  const [plans, cancelled, readiness, family] = await Promise.all([
    query(`${plan} where booking_id = :bookingId`, { bookingId }),
    query(`${cancellations} where booking_id = :bookingId`, { bookingId }),
    query('select passenger_count, verified_count, documents_ready from best_holiday.bh_travel_readiness where booking_id = :bookingId', { bookingId }),
    readFamily ? query(`select customer_id, member_name, relationship, passport_number
      from best_holiday.bh_app_family where booking_id = :bookingId order by family_member_id`, { bookingId }) : [],
  ]);
  return { plan: plans[0], cancellation: cancelled[0], readiness: readiness[0], family };
}

export function configureFinance(app, { render, permitted, flash }) {
  app.get('/bookings/:booking/operations', (req, res) => {
    const booking = id(req.params.booking, 'booking');
    res.redirect(`/bookings/${booking}#invoice`);
  });

  app.get('/payments', permitted(invoicing), async (req, res) => {
    const term = text(req.query.q, 'a receipt, booking or customer', 120, { optional: true });
    const payments = await query(`select p.payment_id, p.booking_id, p.receipt_number,
      to_char(p.payment_date,'YYYY-MM-DD') paid_on, p.payment_type, p.payment_amount, p.payment_method,
      p.payment_status, l.customer_name from best_holiday.bh_app_payments p
      join best_holiday.bh_app_leads l on l.booking_id = p.booking_id
      where (:term is null or instr(upper(p.receipt_number),upper(:term)) > 0
        or to_char(p.booking_id,'TM9') = ltrim(:term,'#') or instr(upper(l.customer_name),upper(:term)) > 0)
      order by p.payment_date desc, p.payment_id desc`, { term });
    render(res, 'payments', 'Payments', { term, payments });
  });

  app.get('/instalments', permitted(manager), async (_req, res) => {
    const [eligible, approved] = await Promise.all([
      query(`select b.booking_id, l.customer_name, d.package_name, b.outstanding_balance
        from best_holiday.bh_booking_balances b join best_holiday.bh_app_leads l on l.booking_id=b.booking_id
        join best_holiday.bh_departure_occupancy d on d.departure_id=b.departure_id
        where b.booking_status in ('PENDING','CONFIRMED') and d.departure_status in ('OPEN','CONFIRMED')
          and d.departure_date >= trunc(cast(systimestamp at time zone 'Asia/Kuala_Lumpur' as date))
          and b.outstanding_balance > 0
          and not exists (select 1 from best_holiday.bh_app_plans p where p.booking_id=b.booking_id)
        order by d.departure_date, b.booking_id`),
      query(`${plan} order by approved_on desc, booking_id desc`),
    ]);
    render(res, 'instalments', 'Instalment review', { eligible, approved });
  });

  app.get('/bookings/:booking/invoice', permitted(invoicing), async (req, res) => {
    const bookingId = id(req.params.booking, 'booking');
    const [invoice] = await query(`${invoiceHeaders} where booking_id = :bookingId`, { bookingId });
    if (!invoice) throw new PublicError(404, 'This booking has no issued invoice.');
    const [flights, receipts] = await Promise.all([
      query(`select flight_leg, flight_no,
          to_char(depart_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') depart_at,
          to_char(arrive_datetime,'YYYY-MM-DD HH24:MI TZH:TZM') arrive_at
        from best_holiday.bh_app_flights where departure_id = :departure order by depart_datetime`,
      { departure: invoice.departure_id }),
      listPayments(bookingId),
    ]);
    render(res, 'invoice', `Invoice ${invoice.invoice_no}`, {
      invoice, flights, receipts: receipts.filter((payment) => payment.payment_status === 'CONFIRMED'),
    });
  });

  app.post('/bookings/:booking/issue-invoice', permitted(invoicing), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation(`
      begin best_holiday.bh_operations.issue_invoice(:staff,:booking,:reference,
        to_date(:issuedOn,'FXYYYY-MM-DD'),:terms); end;`, {
      staff: req.staff.staff_id, booking,
      reference: text(req.body.reference, 'an invoice number', 40),
      issuedOn: date(req.body.issuedOn, 'invoice date'),
      terms: text(req.body.terms, 'a terms version', 40),
    });
    flash(req, res, `/bookings/${booking}/invoice`, 'Invoice issued. The total is now fixed in Oracle.');
  });

  app.post('/bookings/:booking/plan', permitted(manager), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation(`
      begin best_holiday.bh_operations.approve_instalment_plan(:staff,:booking,to_date(:approvedOn,'FXYYYY-MM-DD'),
        to_date(:firstDue,'FXYYYY-MM-DD'),:instalments,:amount,:planId); end;`, {
      staff: req.staff.staff_id, booking,
      approvedOn: date(req.body.approvedOn, 'approval date'), firstDue: date(req.body.firstDue, 'first monthly due date'),
      instalments: id(req.body.instalments, 'instalment count', 9999), amount: money(req.body.amount, 'plan amount'),
      planId: numberOut,
    });
    flash(req, res, `/bookings/${booking}`, 'Instalment plan approved.');
  });

  app.post('/bookings/:booking/payments/:payment/resolve', permitted(accounts), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    const payment = id(req.params.payment, 'payment');
    if (!(await listPayments(booking)).some((row) => row.payment_id === payment)) {
      throw new PublicError(404, 'That payment is outside this booking.');
    }
    await executeOperation('begin best_holiday.bh_operations.resolve_payment(:staff,:payment,:status,:receipt); end;', {
      staff: req.staff.staff_id, payment, status: choice(req.body.status, ['CONFIRMED','FAILED','VOID'], 'payment outcome'),
      receipt: text(req.body.receipt, 'a receipt number', 40, { optional: true }),
    });
    flash(req, res, `/bookings/${booking}`, 'Pending payment resolved.');
  });

  app.post('/bookings/:booking/insurance', permitted(operations), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation(`
      begin best_holiday.bh_operations.add_insurance(:staff,:booking,:customer,:policy,:insuranceId); end;`, {
      staff: req.staff.staff_id, booking, customer: id(req.body.customer, 'booking passenger'),
      policy: text(req.body.policy, 'a policy number', 40), insuranceId: numberOut,
    });
    flash(req, res, `/bookings/${booking}`, 'Insurance linked to the passenger.');
  });

  app.post('/bookings/:booking/insurance/family', permitted(operations), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation(`begin best_holiday.bh_staff_maintenance.add_family_member(
      :staff,:booking,:customer,:name,:relationship,:passport); end;`, {
      staff: req.staff.staff_id, booking, customer: id(req.body.customer, 'booking passenger'),
      name: text(req.body.name, 'the family member name', 120),
      relationship: text(req.body.relationship, 'a relationship', 60, { optional: true }),
      passport: text(req.body.passport, 'a passport number', 30, { optional: true }),
    });
    flash(req, res, `/bookings/${booking}`, 'Family member linked to the passenger policy.');
  });

  app.post('/bookings/:booking/insurance/verify', permitted(operations), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation('begin best_holiday.bh_operations.verify_insurance(:staff,:booking,:customer); end;', {
      staff: req.staff.staff_id, booking, customer: id(req.body.customer, 'booking passenger'),
    });
    flash(req, res, `/bookings/${booking}`, 'Passenger insurance verified.');
  });

  app.post('/bookings/:booking/cancel', permitted(accounts), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    await executeOperation(`
      begin best_holiday.bh_operations.cancel_booking(:staff,:booking,
        to_date(:cancelledOn,'FXYYYY-MM-DD'),:reason,:cancellationId); end;`, {
      staff: req.staff.staff_id, booking, cancelledOn: date(req.body.cancelledOn, 'cancellation date'),
      reason: text(req.body.reason, 'a cancellation reason', 300, { optional: true }),
      cancellationId: numberOut,
    });
    flash(req, res, `/bookings/${booking}`, 'Booking cancelled. Oracle assessed the charge and released the seats.');
  });

  app.post('/bookings/:booking/refund', permitted(accounts), async (req, res) => {
    const booking = id(req.params.booking, 'booking');
    const [existing] = await query(`${cancellations} where booking_id = :booking`, { booking });
    if (!existing) throw new PublicError(409, 'Assess the cancellation before recording a refund.');
    await executeOperation(`
      begin best_holiday.bh_operations.record_refund(:staff,:cancellation,
        to_date(:refundedOn,'FXYYYY-MM-DD'),:amount,:letter,:refundId); end;`, {
      staff: req.staff.staff_id, cancellation: existing.cancellation_id,
      refundedOn: date(req.body.refundedOn, 'refund date'),
      amount: money(req.body.amount, 'refund amount', { allowZero: true }),
      letter: text(req.body.letter, 'a refund letter number', 40), refundId: numberOut,
    });
    flash(req, res, `/bookings/${booking}`, 'Actual refund and letter recorded.');
  });

  app.post('/departures/:departure/confirm', permitted(operations), async (req, res) => {
    const departure = id(req.params.departure, 'departure');
    await executeOperation('begin best_holiday.bh_operations.confirm_departure(:staff,:departure,:leader); end;', {
      staff: req.staff.staff_id, departure, leader: req.body.leader ? id(req.body.leader, 'tour leader') : null,
    });
    flash(req, res, `/departures?updated=${departure}#departure-${departure}`, 'Departure confirmed and leader assignment saved.');
  });

  app.get('/reports', async (_req, res) => {
    const [departures, balances, cancelled, readiness] = await Promise.all([
      listDepartures(),
      query(`select b.booking_id, b.passenger_count, b.first_deposit, b.confirmed_paid, b.outstanding_balance
        from best_holiday.bh_booking_balances b
        where b.outstanding_balance > 0 and exists (
          select 1 from best_holiday.bh_app_payments p where p.booking_id=b.booking_id
            and p.payment_type='DEPOSIT' and p.payment_status='CONFIRMED')
        order by b.booking_id`),
      query(`${cancellations} order by cancelled_on desc, cancellation_id desc`),
      query(`select booking_id, passenger_count, verified_count, documents_ready
        from best_holiday.bh_travel_readiness order by booking_id`),
    ]);
    render(res, 'reports', 'Reports', { departures, balances, cancelled, readiness });
  });
}
