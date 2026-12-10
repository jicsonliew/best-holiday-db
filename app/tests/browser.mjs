import assert from 'node:assert/strict';
import { writeFile, mkdir } from 'node:fs/promises';
import { base, launchBrowser, signIn, onlyAmount } from './browser-support.mjs';
const departure = process.env.BH_TEST_DEPARTURE;
if (!/^[1-9]\d*$/.test(departure || '')) throw new Error('Set BH_TEST_DEPARTURE to the fresh Oracle fixture ID.');
const receipt = `P3-DEP-${departure}`;
const out = process.env.BH_TEST_OUTPUT;
const browser = await launchBrowser();
console.log(`Browser: Chromium ${browser.version()}`);

async function pickCustomer(group, term) {
  await group.locator('[data-customer-term]').fill(term);
  await group.getByRole('button', { name: 'Find', exact: true }).click();
  await group.locator('[data-customer-results] option').nth(1).waitFor({ state: 'attached' });
  const select = group.locator('[data-customer-results]');
  const value = await select.locator('option').nth(1).getAttribute('value');
  await select.selectOption(value);
  return value;
}

async function newBooking(page, firstTerm, secondTerm) {
  await page.goto(`${base}/bookings/new?departure=${departure}`);
  const lead = await pickCustomer(page.locator('[data-customer-picker]').first(), firstTerm);
  await pickCustomer(page.locator('[data-passenger]').first(), firstTerm);
  await page.locator('[data-passenger]').first().getByLabel('Room type').selectOption('1');
  if (secondTerm) {
    await page.getByRole('button', { name: 'Add passenger' }).click();
    await pickCustomer(page.locator('[data-passenger]').nth(1), secondTerm);
    await page.locator('[data-passenger]').nth(1).getByLabel('Room type').selectOption('1');
  }
  await page.getByLabel('Booking date').fill('2031-10-20');
  return lead;
}

async function reviewBooking(page) {
  await page.getByRole('button', { name: 'Review booking' }).click();
  const dialog = page.getByRole('dialog', { name: 'Review booking' });
  await dialog.getByText('Lead customer', { exact: true }).waitFor();
  return dialog;
}

async function repeat(page, action, body) {
  return page.evaluate(async ({ action, body }) => {
    const response = await fetch(action, {
      method: 'POST', headers: { 'X-BH-Form': '1' }, body: new URLSearchParams(body),
    });
    return { status: response.status, result: await response.json() };
  }, { action, body });
}

async function fillDeposit(page, amount, reference, paidOn = '2031-10-20') {
  const form = page.getByTestId('record-payment');
  await form.getByLabel('Payment date').fill(paidOn);
  await form.getByLabel('Amount (MYR)').fill(amount);
  await form.getByLabel('Receipt number').fill(reference);
  const payload = await form.evaluate((element) => [...new FormData(element)]);
  await form.getByRole('button', { name: 'Save payment' }).click();
  return payload;
}

const errors = [];
try {
  const context = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const wrong = await context.newPage();
  await wrong.goto(`${base}/login`);
  await wrong.getByLabel('Username').fill('demo_sales');
  await wrong.getByLabel('Password').fill('wrong-test-password');
  await wrong.getByRole('button', { name: 'Sign in' }).click();
  await wrong.getByRole('alert').filter({ hasText: 'Check your username and password.' }).waitFor();
  await wrong.close();
  console.log('PASS B01: wrong password refused.');

  const page = await signIn(context, 'demo_sales');
  page.on('pageerror', (error) => errors.push(error.name));
  await page.getByText('Mira Example', { exact: true }).waitFor();
  await page.getByRole('link', { name: 'Customers', exact: true }).click();
  const passport = `P3-WEB-${departure}`;
  await page.getByLabel('Full name').fill('Fictional Browser Guest');
  await page.getByLabel('Passport number').fill(passport);
  await page.getByLabel('Passport expiry').fill('2035-12-31');
  await page.getByRole('button', { name: 'Save customer' }).click();
  await page.getByText('Fictional Browser Guest', { exact: true }).waitFor();
  console.log('PASS B02: Sales signed in and registered and searched an individual customer.');

  await newBooking(page, passport, passport);
  await (await reviewBooking(page)).getByRole('button', { name: 'Save booking', exact: true }).click();
  await page.getByRole('alert').filter({ hasText: /already|duplicate|more than once/i }).waitFor();
  assert.equal(await page.getByLabel('Booking date').inputValue(), '2031-10-20');
  assert.equal(await page.locator('[data-passenger]').count(), 2);
  console.log('PASS B13: Oracle rejected the duplicate passenger and the booking form retained its entries.');

  const customer = await newBooking(page, passport, 'DEMO-PASS-002');
  const review = await reviewBooking(page);
  const bookingPayload = await page.locator('#new-booking').evaluate((element) => [...new FormData(element)]);
  await review.getByRole('button', { name: 'Save booking', exact: true }).click();
  await page.waitForURL(/\/bookings\/\d+$/);
  const booking = page.url().split('/').at(-1);
  await page.getByRole('status').filter({ hasText: 'was saved' }).waitFor();
  assert.equal(await page.locator('#passengers').getByRole('row').filter({ hasText: 'Fictional Browser Guest' }).count(), 1);
  const paymentPayload = await fillDeposit(page, '300', receipt);
  await page.getByRole('status').filter({ hasText: 'was recorded' }).waitFor();
  assert.equal(onlyAmount(await page.getByTestId('confirmed-paid').innerText()), '300.00');
  assert.equal(onlyAmount(await page.getByTestId('outstanding').innerText()), '1700.00');
  console.log(`PASS B03: Booking #${booking}, two passengers, confirmed MYR 300 deposit, MYR 1700 due.`);

  assert.deepEqual(await repeat(page, '/bookings', bookingPayload), { status: 200, result: { redirect: `/bookings/${booking}` } });
  assert.deepEqual(await repeat(page, `/bookings/${booking}/payments`, paymentPayload), { status: 200, result: { redirect: `/bookings/${booking}` } });
  assert.equal(onlyAmount(await page.getByTestId('confirmed-paid').innerText()), '300.00');
  console.log('PASS B14: Replayed booking and deposit submissions returned the original booking without another write.');

  if (out) {
    await mkdir(out, { recursive: true });
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.screenshot({ path: `${out}/phase3-booking.png`, fullPage: true });
  }

  await fillDeposit(page, '2000', `P3-REJECT-${departure}`);
  await page.getByRole('alert').filter({ hasText: 'Payment would exceed the booking total.' }).waitFor();
  console.log('PASS B04: Oracle refused the overpayment and the browser displayed its message.');
  assert.equal(await page.getByTestId('record-payment').getByLabel('Amount (MYR)').inputValue(), '2000');
  assert.equal(onlyAmount(await page.getByTestId('confirmed-paid').innerText()), '300.00');

  await newBooking(page, 'DEMO-PASS-003');
  await (await reviewBooking(page)).getByRole('button', { name: 'Save booking', exact: true }).click();
  await page.getByRole('alert').filter({ hasText: 'Departure capacity would be exceeded.' }).waitFor();
  console.log('PASS B05: Oracle refused the third passenger on the two-seat departure.');

  const blocked = await page.evaluate(async ({ departure }) => {
    const token = document.querySelector('input[name="_csrf"]').value;
    const response = await fetch(`/departures/${departure}/price`, {
      method: 'POST', body: new URLSearchParams({ _csrf: token, price: '1500', staffId: '4' }),
    });
    return { status: response.status, html: await response.text() };
  }, { departure });
  assert.equal(blocked.status, 403);
  assert.match(blocked.html, /staff role cannot perform this action/);
  console.log('PASS B06: Sales received HTTP 403 when attempting manager price change with a spoofed staff ID.');

  await page.goto(`${base}/bookings`);
  await page.getByLabel('Find booking').fill(`#${booking}`);
  await page.getByRole('button', { name: 'Search', exact: true }).click();
  await page.getByRole('link', { name: `#${booking}`, exact: true }).waitFor();
  assert.equal(await page.locator('tbody tr').count(), 1);
  console.log('PASS B15: Booking search returns the Oracle booking by reference.');

  assert.deepEqual(errors, []);
  if (out) await writeFile(`${out}/created-booking.json`, JSON.stringify({ departure, booking, customer, receipt }, null, 2) + '\n');
  console.log(`ORACLE_FIXTURE booking=${booking} departure=${departure} customer=${customer} receipt=${receipt}`);
} finally {
  await browser.close();
}
