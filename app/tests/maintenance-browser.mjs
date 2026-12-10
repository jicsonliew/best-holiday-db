import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import { base, launchBrowser, signIn } from './browser-support.mjs';

const fixture = process.env.BH_TEST_DEPARTURE;
const booking = process.env.BH_TEST_BOOKING;
if (![fixture, booking].every((value) => /^[1-9]\d*$/.test(value || ''))) {
  throw new Error('Set BH_TEST_DEPARTURE and BH_TEST_BOOKING to the browser suite fixture.');
}
const out = process.env.BH_TEST_OUTPUT;
const browser = await launchBrowser();
const notice = (page, message) => page.getByRole('status').filter({ hasText: message }).waitFor();
const button = (scope, name) => scope.getByRole('button', { name, exact: true });
const errors = [];
const open = async (name, viewport = { width: 1280, height: 800 }) => {
  const context = await browser.newContext({ viewport });
  const page = await signIn(context, name);
  page.on('pageerror', (error) => errors.push(error.name));
  return page;
};

try {
  const sales = await open('demo_sales');
  await sales.goto(`${base}/customers?q=P3-WEB-${fixture}`);
  await sales.getByRole('link', { name: 'Fictional Browser Guest' }).click();
  const customer = sales.url().split('/').at(-1);
  await sales.getByRole('link', { name: `#${booking}`, exact: true }).waitFor();
  assert.equal(await sales.getByLabel('Passport expiry').inputValue(), '2035-12-31');
  await sales.locator('input[name="phone"]').fill('0300000000');
  await button(sales, 'Update customer').click();
  await notice(sales, 'Customer details updated.');
  assert.equal(await sales.locator('input[name="phone"]').inputValue(), '0300000000');
  const denied = await sales.goto(`${base}/audit`);
  assert.equal(denied.status(), 403);
  console.log('PASS B17: Sales found customer history and updated contact details. Manager audit access was denied.');

  const manager = await open('demo_manager');
  await manager.goto(`${base}/tours`);
  const packageName = `Fictional Coral Bay ${fixture}`;
  const form = manager.locator('#new-package form');
  await form.getByLabel('Package name').fill(packageName);
  await form.getByLabel('Destination').fill('Coral Bay training destination');
  await form.getByLabel('Hotel').fill('Fictional Coral Hotel');
  await form.getByLabel('Meals').fill('Breakfast, lunch and dinner');
  await form.getByLabel('Itinerary').fill('Day 1: fictional arrival and welcome.');
  await button(form, 'Create package').click();
  await notice(manager, 'Tour package created.');
  const packageId = new URL(manager.url()).hash.split('-').at(-1);
  const tour = manager.locator(`#package-${packageId}`);
  await tour.getByText('Edit package', { exact: true }).click();
  await tour.getByLabel('Itinerary').fill('Day 1: fictional coastal tour.');
  await button(tour, 'Save package changes').click();
  await notice(manager, 'Tour package updated.');
  await tour.locator('.preserve-lines').filter({ hasText: 'Day 1: fictional coastal tour.' }).waitFor();

  await manager.goto(`${base}/departures#new-departure`);
  const schedule = manager.locator('#new-departure');
  await schedule.getByLabel('Tour package').selectOption(packageId);
  await schedule.getByLabel('Departure date').fill('2031-12-10');
  await schedule.getByLabel('Return date').fill('2031-12-13');
  await schedule.getByLabel('Maximum seats').fill('24');
  await schedule.getByLabel('Initial price (MYR)').fill('850');
  await button(schedule, 'Schedule departure').click();
  await notice(manager, 'Departure scheduled.');
  const departure = new URL(manager.url()).hash.split('-').at(-1);
  const trip = manager.locator(`#departure-${departure}`);
  await trip.getByText('Edit schedule or capacity', { exact: true }).click();
  await trip.getByLabel('Maximum seats').fill('22');
  await button(trip, 'Save schedule changes').click();
  await notice(manager, 'Departure schedule updated.');
  await trip.getByText('0 / 22', { exact: true }).waitFor();

  const ops = await open('demo_ops');
  await ops.goto(`${base}/departures#departure-${departure}`);
  const opsTrip = ops.locator(`#departure-${departure}`);
  await opsTrip.getByText('Add flight leg', { exact: true }).click();
  const leg = opsTrip.locator('form[action$="/flights"]');
  await leg.getByLabel('Flight number').fill('BH905');
  await leg.getByLabel('Local departure time').fill('2031-12-10 08:00 +08:00');
  await leg.getByLabel('Local arrival time').fill('2031-12-10 07:00 +08:00');
  await button(leg, 'Save flight leg').click();
  await leg.getByRole('alert').filter({ hasText: 'arrival after departure' }).waitFor();
  assert.equal(await leg.getByLabel('Flight number').inputValue(), 'BH905');
  await leg.getByLabel('Local arrival time').fill('2031-12-10 11:00 +08:00');
  await button(leg, 'Save flight leg').click();
  await notice(ops, 'Flight leg added.');
  await opsTrip.getByText('Edit BH905', { exact: true }).click();
  const edit = opsTrip.locator('form[action*="/flights/"]');
  const flightId = (await edit.getAttribute('action')).split('/').at(-1);
  await edit.getByLabel('Flight number').fill('BH906');
  await button(edit, 'Save flight changes').click();
  await notice(ops, 'Flight leg updated.');
  await opsTrip.getByText('Outbound · BH906', { exact: true }).waitFor();
  console.log('PASS B18: Package, itinerary, departure, capacity and flight maintenance committed; invalid flight arrival retained form entries.');

  await manager.goto(`${base}/departures#departure-${departure}`);
  await trip.getByLabel('New departure price (MYR)').fill('875');
  await button(trip, 'Update price').click();
  await notice(manager, 'Departure price updated.');
  await trip.getByText(/875\.00/).waitFor();

  await sales.goto(`${base}/bookings/new?lead=${customer}&departure=${departure}`);
  await sales.getByLabel('Booking source').selectOption('1');
  await sales.getByLabel('Booking date').fill('2031-12-01');
  await sales.locator('[data-passenger]').first().getByLabel('Room type').selectOption('1');
  await button(sales, 'Add passenger').click();
  const passenger = sales.locator('[data-passenger]').nth(1);
  await passenger.locator('[data-customer-term]').fill('DEMO-PASS-002');
  await button(passenger, 'Find').click();
  await passenger.locator('[data-customer-results] option[value="2"]').waitFor({ state: 'attached' });
  await passenger.locator('[data-customer-results]').selectOption('2');
  await passenger.getByLabel('Room type').selectOption('1');
  await button(sales, 'Review booking').click();
  const review = sales.getByRole('dialog', { name: 'Review booking' });
  await review.getByText('Example Trail Travel').waitFor();
  await review.getByText(/1,750\.00/).waitFor();
  await button(review, 'Save booking').click();
  await sales.waitForURL(/\/bookings\/\d+$/);
  const removalBooking = sales.url().split('/').at(-1);
  const person = sales.getByRole('row').filter({ hasText: 'Bo Sample' });
  await button(person, 'Remove passenger').click();
  await button(sales.getByRole('dialog', { name: 'Confirm action' }), 'Confirm action').click();
  await notice(sales, 'Passenger removed and seat released.');
  assert.equal(await person.count(), 0);
  console.log('PASS B19: Manager price reflected in review; agent booking saved; pre-payment passenger removal released a seat.');

  await manager.goto(`${base}/staff`);
  const candidate = manager.locator('details').filter({ hasText: 'demo_ops' });
  await candidate.locator('summary').click();
  const staffName = candidate.getByLabel('Staff name');
  const originalName = await staffName.inputValue();
  await staffName.fill(originalName + ' QA');
  await button(candidate, 'Save staff changes').click();
  await notice(manager, 'Staff directory and access role updated.');
  await manager.locator('details').filter({ hasText: originalName + ' QA' }).locator('summary').click();
  await candidate.getByLabel('Staff name').fill(originalName);
  await button(candidate, 'Save staff changes').click();
  await notice(manager, 'Staff directory and access role updated.');
  await manager.goto(`${base}/audit?q=FLIGHT`);
  await manager.getByRole('row').filter({ hasText: 'BH906' }).filter({ hasText: `#${flightId}` }).waitFor();
  console.log('PASS B20: Manager updated and restored staff details and retrieved actor-attributed flight audit.');

  await sales.goto(`${base}/bookings`);
  await sales.getByRole('heading', { name: 'Upcoming departures' }).waitFor();
  assert.equal(await sales.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
  if (out) {
    await mkdir(out, { recursive: true });
    await sales.screenshot({ path: `${out}/phase3-desk.png`, fullPage: true });
  }
  const mobile = await open('demo_sales', { width: 390, height: 844 });
  await mobile.goto(`${base}/bookings/new?lead=${customer}&departure=${departure}`);
  await mobile.getByLabel('Room type').selectOption('1');
  await button(mobile, 'Review booking').focus();
  await mobile.keyboard.press('Enter');
  await mobile.getByRole('dialog', { name: 'Review booking' }).waitFor();
  assert.equal(await mobile.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
  console.log('PASS B21: 1280 × 800 desk and 390 × 844 booking fit without page-level horizontal overflow; keyboard review opens.');
  assert.deepEqual(errors, []);
  if (out) await writeFile(`${out}/maintenance.json`, JSON.stringify({ fixture, packageId, departure, customer, removalBooking }) + '\n');
  console.log(`ORACLE_MAINTENANCE package=${packageId} departure=${departure} customer=${customer} booking=${removalBooking}`);
} finally {
  await browser.close();
}
