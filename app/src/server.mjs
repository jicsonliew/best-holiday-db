import express from 'express';
import session from 'express-session';
import { randomBytes, timingSafeEqual } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { createBooking, connectDatabase, closeDatabase, executeOperation, numberOut, searchCustomers } from './db.mjs';
import { findStaff, listBookings, listDepartures, findBooking, listRooms, listPassengers, listPayments, listTours, listFlights, listAgents } from './read.mjs';
import { bookingHandoff } from './booking-handoff.mjs';
import { configureStaff } from './staff.mjs';
import { submitOnce } from './submissions.mjs';
import { verifyPassword } from './passwords.mjs';
import { configureFinance, listLeaders, loadOperations } from './finance.mjs';
import { PublicError, text, id, ids, date, money, choice } from './inputs.mjs';

const port = Number(process.env.PORT || 3080);
const sessionSecret = process.env.SESSION_SECRET;
if (!Number.isInteger(port) || port < 1 || port > 65535 || !sessionSecret || Buffer.byteLength(sessionSecret) < 32) {
  console.error('Set a valid PORT and a SESSION_SECRET of at least 32 bytes in app/.env.');
  process.exit(1);
}

const app = express();
app.disable('x-powered-by');
app.set('view engine', 'ejs');
app.set('views', fileURLToPath(new URL('../views/', import.meta.url)));
app.use(express.static(fileURLToPath(new URL('../public/', import.meta.url))));
app.use((req, res, next) => {
  res.set({
    'Content-Security-Policy': "default-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
  });
  next();
});
app.use(express.urlencoded({ extended: false, limit: '24kb', parameterLimit: 230 }));
app.use(session({
  name: 'bh.staff',
  secret: sessionSecret,
  resave: false,
  saveUninitialized: false,
  cookie: { httpOnly: true, sameSite: 'strict', maxAge: 8 * 60 * 60 * 1000 },
}));

const currency = new Intl.NumberFormat('en-MY', { style: 'currency', currency: 'MYR', currencyDisplay: 'narrowSymbol' });
const friendlyDate = new Intl.DateTimeFormat('en-MY', { dateStyle: 'medium', timeZone: 'UTC' });
const day = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Asia/Kuala_Lumpur' });
const grant = (staff, roles) => Boolean(staff && roles.includes(staff.access_level));
const sales = ['SALES', 'MANAGER'];
const accounts = ['ACCOUNTS', 'MANAGER'];
const paymentRoles = ['SALES', ...accounts];
const paymentMethods = ['BANK_TRANSFER', 'CHEQUE', 'CASH', 'CREDIT_CARD'];
const contexts = ['STANDARD', 'TRAVEL_FAIR'];

app.use((req, res, next) => {
  res.locals.staff = null;
  res.locals.currentPath = req.path;
  res.locals.today = day.format(new Date());
  res.locals.dateLabel = (value) => value ? friendlyDate.format(new Date(value + 'T00:00:00Z')) : '—';
  res.locals.money = (amount) => amount === null || amount === undefined ? '—' : currency.format(amount);
  res.locals.label = (code) => ({
    MANAGER: 'Manager', OPERATIONS: 'Operations', ACCOUNTS: 'Accounts', SALES: 'Sales',
  }[code] ?? String(code ?? '').toLowerCase().replaceAll('_', ' ').replace(/^./, (char) => char.toUpperCase()));
  res.locals.grant = grant;
  res.locals.newSubmission = () => randomBytes(24).toString('hex');
  res.locals.notice = req.session.notice ?? null;
  if (req.session.notice) delete req.session.notice;

  if (req.method === 'POST') {
    const incoming = typeof req.body?._csrf === 'string' ? Buffer.from(req.body._csrf) : Buffer.alloc(0);
    const expected = typeof req.session.csrf === 'string' ? Buffer.from(req.session.csrf) : Buffer.alloc(0);
    if (!expected.length || incoming.length !== expected.length || !timingSafeEqual(incoming, expected)) {
      return next(new PublicError(403, 'This form has expired. Open it again before submitting.'));
    }
  }
  next();
});

function render(res, view, title, locals = {}, status = 200) {
  return res.status(status).render('layout', { view, title, ...locals });
}

function csrf(req, res) {
  req.session.csrf ||= randomBytes(32).toString('hex');
  res.locals.csrf = req.session.csrf;
}

function flash(req, res, url, message) {
  req.session.notice = message;
  if (req.get('X-BH-Form') === '1') return res.json({ redirect: url });
  res.redirect(303, url);
}

function permitted(roles) {
  return (req, res, next) => {
    if (!grant(req.staff, roles)) return next(new PublicError(403, 'Your staff role cannot perform this action.'));
    next();
  };
}

function regenerate(req) {
  return new Promise((resolve, reject) => req.session.regenerate((error) => error ? reject(error) : resolve()));
}

const attempts = new Map();
function allowLogin(key) {
  const now = Date.now();
  for (const [entry, value] of attempts) if (value.until <= now) attempts.delete(entry);
  const request = attempts.get(key) ?? { count: 0, until: now + 300_000 };
  if (request.count >= 16 || (!attempts.has(key) && attempts.size >= 256)) {
    throw new PublicError(429, 'Too many sign-in attempts. Try again in five minutes.');
  }
  request.count++;
  attempts.set(key, request);
}

app.get('/health', (_req, res) => res.json({ status: 'ok' }));
app.get('/login', (req, res) => {
  if (req.session.staffId) return res.redirect('/bookings');
  csrf(req, res);
  render(res, 'login', 'Staff sign in', { loginError: null });
});
app.post('/login', async (req, res) => {
  const username = text(req.body.username, 'your staff username', 80).toLowerCase();
  const password = req.body.password;
  if (typeof password !== 'string' || !password || password.length > 128) {
    throw new PublicError(422, 'Enter your staff password.');
  }
  const key = req.ip;
  allowLogin(key);
  const staff = await findStaff(username);
  if (!await verifyPassword(password, staff?.password_hash)) {
    csrf(req, res);
    return render(res, 'login', 'Staff sign in', { loginError: 'Check your username and password.' }, 401);
  }
  attempts.delete(key);
  await regenerate(req);
  req.session.staffId = staff.staff_id;
  req.session.username = staff.username;
  csrf(req, res);
  res.redirect(303, '/bookings');
});

app.use(async (req, res, next) => {
  if (!req.session.staffId) {
    if (req.path.startsWith('/api/') || req.get('X-BH-Form') === '1') {
      return res.status(401).json({ message: 'Your session has expired. Sign in again in a separate tab.' });
    }
    return res.redirect('/login');
  }
  req.staff = await findStaff(req.session.username, req.session.staffId);
  if (!req.staff) {
    await regenerate(req);
    return res.redirect('/login');
  }
  res.locals.staff = req.staff;
  csrf(req, res);
  next();
});

app.post('/logout', (req, res, next) => req.session.destroy((error) => {
  if (error) return next(error);
  res.clearCookie('bh.staff');
  res.redirect(303, '/login');
}));
app.get('/', (_req, res) => res.redirect('/bookings'));

app.get('/customers', permitted(sales), async (req, res) => {
  const term = text(req.query.q, 'a name, passport or ID', 120, { optional: true });
  const matches = term ? await searchCustomers(req.staff.staff_id, term) : [];
  render(res, 'customers', 'Customers', { term: term ?? '', matches });
});

app.get('/api/customers', permitted(sales), async (req, res) => {
  const term = text(req.query.q, 'a name, passport or ID', 120);
  const matches = await searchCustomers(req.staff.staff_id, term);
  res.json(matches.map(({ customer_id, customer_name, passport_number }) => ({ customer_id, customer_name, passport_number })));
});

app.post('/customers', permitted(sales), async (req, res) => {
  const passport = text(req.body.passport, 'a passport number', 30).toUpperCase();
  const result = await executeOperation(`
    begin best_holiday.bh_operations.find_or_register_customer(
      :staff, :name, :passport, to_date(:expiry,'FXYYYY-MM-DD'), :customerId, :ic, :phone); end;`, {
    staff: req.staff.staff_id, name: text(req.body.name, 'the customer name', 120),
    passport, expiry: date(req.body.expiry, 'passport expiry date'), customerId: numberOut,
    ic: text(req.body.ic, 'an IC number', 30, { optional: true }),
    phone: text(req.body.phone, 'a phone number', 30, { optional: true }),
  });
  flash(req, res, `/customers?q=${encodeURIComponent(passport)}`, `Customer #${result.customerId} is ready to book.`);
});

app.get('/departures', async (req, res) => {
  const canManageGroups = grant(req.staff, ['OPERATIONS', 'MANAGER']);
  const managerCanSchedule = grant(req.staff, ['MANAGER']);
  const packageId = req.query.package ? id(req.query.package, 'package') : null;
  const updated = req.query.updated ? id(req.query.updated, 'departure') : null;
  const term = text(req.query.q, 'a departure or destination', 120, { optional: true });
  const [departures, leaders, packages, flights] = await Promise.all([
    listDepartures({ packageId, term }), canManageGroups ? listLeaders() : [], managerCanSchedule ? listTours() : [], listFlights(),
  ]);
  render(res, 'departures', 'Departures', { departures, leaders, canManageGroups, packages, flights, packageId, term, updated });
});

app.get('/bookings', async (req, res) => {
  const bookingStatuses = ['CONFIRMED', 'PENDING', 'CANCELLED', 'COMPLETED'];
  const status = req.query.status ? choice(req.query.status, bookingStatuses, 'booking status') : null;
  const term = text(req.query.q, 'a booking, customer or departure', 120, { optional: true });
  const [bookings, departures] = await Promise.all([listBookings(status, term), listDepartures()]);
  const upcoming = departures.filter((item) => item.departure_on >= res.locals.today
    && ['OPEN', 'CONFIRMED'].includes(item.departure_status));
  render(res, 'bookings', 'Booking desk', { bookings, status, bookingStatuses, term, upcoming });
});

app.get('/bookings/new', permitted(sales), async (req, res) => {
  const departure = req.query.departure === undefined ? null : id(req.query.departure, 'departure');
  const lead = req.query.lead === undefined ? null : id(req.query.lead, 'lead customer');
  const [departures, rooms, matches, agents] = await Promise.all([
    listDepartures(), listRooms(), lead ? searchCustomers(req.staff.staff_id, String(lead)) : [], listAgents(),
  ]);
  render(res, 'booking-new', 'New booking', {
    departures: departures.filter((item) => ['OPEN', 'CONFIRMED'].includes(item.departure_status)),
    rooms, departure, agents, lead: matches.find((item) => item.customer_id === lead),
  });
});

app.post('/bookings', permitted(sales), async (req, res) => {
  return submitOnce(req, res, async () => {
    const passengers = ids(req.body.passenger, 'passenger');
    const rooms = ids(req.body.room, 'room type');
    if (passengers.length !== rooms.length) throw new PublicError(422, 'Choose one room type for each passenger.');
    const bookingId = await createBooking(req.staff.staff_id, {
      passengers, rooms, lead: id(req.body.lead, 'lead customer'),
      departure: id(req.body.departure, 'departure'), bookedOn: date(req.body.bookedOn, 'booking date'),
      agent: req.body.agent ? id(req.body.agent, 'travel agent') : null,
    });
    return [`/bookings/${bookingId}`, `Booking #${bookingId} was saved. Record a deposit to confirm it.`];
  }, flash);
});

app.get('/bookings/:booking', async (req, res) => {
  const bookingId = id(req.params.booking, 'booking');
  const [bookings, passengers, payments, rooms, operations] = await Promise.all([
    findBooking(bookingId), listPassengers(bookingId), listPayments(bookingId), listRooms(),
    loadOperations(bookingId, grant(req.staff, ['OPERATIONS', 'MANAGER'])),
  ]);
  if (!bookings[0]) throw new PublicError(404, 'This booking was not found.');
  render(res, 'booking-detail', `Booking #${bookingId}`, {
    booking: bookings[0], passengers, payments, rooms, paymentMethods, contexts, ...operations,
    handoff: bookingHandoff(bookings[0], payments, operations, req.staff.access_level),
  });
});

app.post('/bookings/:booking/passengers', permitted(sales), async (req, res) => {
  const booking = id(req.params.booking, 'booking');
  await executeOperation('begin best_holiday.bh_operations.add_passenger(:staff,:booking,:customer,:room); end;', {
    staff: req.staff.staff_id, booking, customer: id(req.body.customer, 'customer'), room: id(req.body.room, 'room type'),
  });
  flash(req, res, `/bookings/${booking}`, 'Passenger added.');
});

app.post('/bookings/:booking/payments', permitted(paymentRoles), async (req, res) => {
  return submitOnce(req, res, async () => {
    const booking = id(req.params.booking, 'booking');
    const paymentType = choice(req.body.paymentType, ['DEPOSIT', 'BALANCE', 'INSTALMENT'], 'payment type');
    if (paymentType !== 'DEPOSIT' && !grant(req.staff, accounts)) throw new PublicError(403, 'Only Accounts or a manager can record a balance or instalment.');
    const result = await executeOperation(`
      begin best_holiday.bh_operations.record_payment(:staff,:booking,to_date(:paidOn,'FXYYYY-MM-DD'),
        :paymentType,:amount,:method,:receipt,:paymentId,:context,:status); end;`, {
      staff: req.staff.staff_id, booking, paymentType, paidOn: date(req.body.paidOn, 'payment date'),
      amount: money(req.body.amount, 'payment amount'), method: choice(req.body.method, paymentMethods, 'payment method'),
      receipt: text(req.body.receipt, 'a receipt number', 40, { optional: true }), paymentId: numberOut,
      context: choice(req.body.context, contexts, 'payment context'),
      status: choice(req.body.status, ['CONFIRMED', 'PENDING'], 'payment status'),
    });
    return [`/bookings/${booking}`, `Payment #${result.paymentId} was recorded.`];
  }, flash);
});

app.post('/departures/:departure/price', permitted(['MANAGER']), async (req, res) => {
  await executeOperation('begin best_holiday.bh_operations.set_departure_price(:staff,:departure,:price); end;', {
    staff: req.staff.staff_id, departure: id(req.params.departure, 'departure'),
    price: money(req.body.price, 'departure price'),
  });
  const departure = id(req.params.departure, 'departure');
  flash(req, res, `/departures?updated=${departure}#departure-${departure}`, 'Departure price updated.');
});

configureFinance(app, { render, permitted, flash });
configureStaff(app, { render, permitted, flash });

app.use((_req, _res, next) => next(new PublicError(404, 'This page was not found.')));
app.use((error, req, res, next) => {
  if (res.headersSent) return next(error);
  const selected = error instanceof PublicError ? error
    : error.type === 'entity.too.large' || error.type === 'parameters.too.many'
      ? new PublicError(413, 'This form is too large. Reduce the number of entries and try again.')
      : oracleError(error);
  if (!selected) console.error(`Request failed (${error.code || error.name || 'unknown error'}).`);
  const message = selected?.message || 'The request could not be completed. Check that Oracle is running and try again.';
  const status = selected?.status || 500;
  if (req.path.startsWith('/api/') || req.get('X-BH-Form') === '1') return res.status(status).json({ message });
  const match = /^\/bookings\/(\d+)/.exec(req.path);
  const financePath = /\/(operations|issue-invoice|plan|insurance|verify|cancel|refund|resolve)$/.test(req.path);
  const back = match ? `/bookings/${match[1]}${financePath ? '/operations' : ''}` : req.path === '/bookings' && req.method === 'POST' ? '/bookings/new'
    : req.path.startsWith('/customers') ? '/customers' : req.path.startsWith('/departures') ? '/departures' : '/bookings';
  render(res, 'error', 'Action not completed', { message, back }, status);
});

function oracleError(error) {
  const code = Number(error.errorNum);
  if (code >= 20101 && code <= 20117) {
    const message = /^ORA-\d+: ([^\n]+)/.exec(error.message)?.[1]?.trim() || 'Oracle rejected this action.';
    return new PublicError(code === 20101 ? 403 : 409, message);
  }
  if (code === 1) {
    if (error.message.includes('UQ_PAYMENT_RECEIPT')) return new PublicError(409, 'That receipt number is already recorded.');
    if (error.message.includes('UQ_REFUND_LETTER')) return new PublicError(409, 'That refund letter number is already recorded.');
    return new PublicError(409, 'This entry conflicts with an existing record. Check the reference number.');
  }
  if (code === 2291) return new PublicError(409, 'A selected record is no longer available. Refresh and choose it again.');
  return null;
}

try {
  await connectDatabase();
  const server = app.listen(port, '127.0.0.1');
  server.once('listening', () => console.log(`Best Holiday staff workspace: http://127.0.0.1:${port}`));
  server.once('error', async (error) => {
    const message = error.code === 'EADDRINUSE'
      ? `Port ${port} is already in use. If Best Holiday is running, open http://127.0.0.1:${port}/login. Otherwise, set a free PORT in app/.env and start again.`
      : `Unable to start the staff server (${error.code || 'listen error'}).`;
    console.error(message);
    process.exitCode = 1;
    await closeDatabase();
  });
  for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => server.close(async () => {
    await closeDatabase();
    process.exit(0);
  }));
} catch (error) {
  console.error(`Unable to start the staff workspace (${error.code || error.name}). Check local Oracle and app/.env.`);
  process.exitCode = 1;
}
