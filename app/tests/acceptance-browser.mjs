import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import { base, launchBrowser, onlyAmount, signIn } from './browser-support.mjs';

const mainTrip = process.env.BH_HANDOFF_TRIP;
const refundTrip = process.env.BH_REFUND_TRIP;
const baseline = process.env.BH_ACCEPTANCE_BASELINE === '1';
const output = process.env.BH_TEST_OUTPUT;
assert([mainTrip, refundTrip].every((value) => /^[1-9]\d*$/.test(value || '')) && mainTrip !== refundTrip,
  'Set BH_HANDOFF_TRIP and BH_REFUND_TRIP to different fresh Oracle fixture IDs.');

const browser = await launchBrowser();
const errors = [];
const button = (scope, name) => scope.getByRole('button', { name, exact: true });
const field = (scope, name) => scope.getByLabel(name, { exact: true });
const notice = (page, message) => page.getByRole('status').filter({ hasText: message }).waitFor();
const dialog = (page) => page.getByRole('dialog', { name: 'Confirm action' });

async function open(role, mobile = false) {
  const context = await browser.newContext({ viewport: mobile ? { width: 390, height: 844 } : { width: 1280, height: 800 } });
  const page = await signIn(context, 'demo_' + role);
  page.on('pageerror', (error) => errors.push(error.name));
  return page;
}

async function findBooking(page, id) {
  await page.goto(base + '/bookings');
  await field(page, 'Find booking').fill('#' + id);
  await button(page, 'Search').click();
  await page.getByRole('link', { name: '#' + id, exact: true }).click();
  await page.waitForURL(`**/bookings/${id}`);
}

async function pick(picker, term) {
  await picker.locator('[data-customer-term]').fill(term);
  await button(picker, 'Find').click();
  const option = picker.locator('[data-customer-results] option').nth(1);
  await option.waitFor({ state: 'attached' });
  await picker.locator('[data-customer-results]').selectOption(await option.getAttribute('value'));
}

async function create(page, trip, party) {
  const name = 'Fictional Handoff Guest ' + trip;
  const passport = 'P31-' + trip;
  await page.goto(base + '/customers');
  await field(page, 'Full name').fill(name);
  await field(page, 'Passport number').fill(passport);
  await field(page, 'Passport expiry').fill('2035-12-31');
  await button(page, 'Save customer').click();
  await notice(page, 'is ready to book');
  const row = page.getByRole('row').filter({ hasText: passport });
  const customer = (await row.getByRole('link', { name, exact: true }).getAttribute('href')).split('/').at(-1);
  await page.goto(`${base}/bookings/new?departure=${trip}&lead=${customer}`);
  await field(page, 'Booking date').fill('2031-10-20');
  await page.locator('[data-passenger]').first().locator('[name="room"]').selectOption('1');
  if (party === 2) {
    await button(page, 'Add passenger').click();
    const extra = page.locator('[data-passenger]').nth(1);
    await pick(extra, 'DEMO-PASS-002');
    await extra.locator('[name="room"]').selectOption('4');
  }
  await button(page, 'Review booking').click();
  await button(page.getByRole('dialog', { name: 'Review booking' }), 'Save booking').click();
  await page.waitForURL(/\/bookings\/\d+$/);
  await notice(page, 'was saved');
  return { id: page.url().split('/').at(-1), customer, name, trip, party };
}

async function state(page, booking, { status = 'Confirmed', paid, due, invoice = false, receipts = [], pending = 0 }) {
  assert.match(await page.getByRole('heading', { level: 1 }).innerText(), new RegExp('Booking #' + booking.id + '$'));
  const bookingStatus = baseline ? page.locator('.page-heading .status') : page.getByTestId('booking-status');
  assert.equal((await bookingStatus.innerText()).trim(), status);
  assert.equal(onlyAmount(await page.getByTestId('confirmed-paid').innerText()), paid);
  assert.equal(onlyAmount(await page.getByTestId('outstanding').innerText()), due);
  const passengers = page.locator('#passengers tbody tr');
  assert.equal(await passengers.count(), booking.party);
  assert.match(await passengers.filter({ hasText: booking.name }).innerText(), /TWIN/i);
  if (booking.party === 2) assert.match(await passengers.filter({ hasText: 'Bo Sample' }).innerText(), /SINGLE/i);
  const issued = page.locator('#invoice').getByText('Issued total', { exact: false });
  if (invoice) assert.equal(onlyAmount(await issued.innerText()), '2100.00');
  else assert.equal(await issued.count(), 0);
  for (const [receipt, amount, paymentStatus] of receipts) {
    const row = page.locator('#booking-payment-table tbody tr').filter({ hasText: receipt });
    assert.equal(await row.count(), 1, receipt);
    assert.match(await row.innerText(), new RegExp(paymentStatus, 'i'));
    assert.equal(onlyAmount(await row.locator('td').last().innerText()), amount);
  }
  if (!baseline && pending) assert.match(await page.getByTestId('pending-payment-summary').innerText(), /1 pending/);
}

async function savePayment(page, { type = 'DEPOSIT', date = '2031-10-20', amount, receipt, status = 'CONFIRMED' }) {
  const form = page.getByTestId('record-payment');
  await form.locator('[name="paymentType"]').selectOption(type);
  await field(form, 'Payment date').fill(date);
  await field(form, 'Amount (MYR)').fill(amount);
  await field(form, 'Receipt number').fill(receipt);
  await form.locator('[name="status"]').selectOption(status);
  await button(form, 'Save payment').click();
}

async function nextAction(page, text) {
  if (!baseline) await page.getByRole('region', { name: 'Next actions' }).getByText(text, { exact: true }).waitFor();
}

try {
  if (output) await mkdir(output, { recursive: true });
  console.log(`Chromium ${browser.version()} | ${baseline ? 'baseline' : 'retest'}`);
  const sales = await open('sales');
  const booking = await create(sales, mainTrip, 2);
  const initial = `P31-DEP-${mainTrip}`;
  const confirmed = [[initial, '300.00', 'Confirmed']];
  await state(sales, booking, { status: 'Pending', paid: '0.00', due: '2100.00' });
  await nextAction(sales, 'Record the deposit');
  await savePayment(sales, { amount: '300', receipt: initial });
  await notice(sales, 'was recorded');
  await state(sales, booking, { paid: '300.00', due: '1800.00', receipts: confirmed });
  assert.deepEqual(await sales.getByTestId('record-payment').locator('select[name="paymentType"] option').evaluateAll((options) => options.map((item) => item.value)), ['DEPOSIT']);
  assert.equal(await sales.getByTestId('approve-plan').count(), 0);
  console.log(`PASS A01 Sales #${booking.id}: two named travellers, Twin and Single, MYR 300 paid / 1,800 due; deposit only.`);

  const accounts = await open('accounts');
  await findBooking(accounts, booking.id);
  await state(accounts, booking, { paid: '300.00', due: '1800.00', receipts: confirmed });
  const accountPayments = accounts.getByTestId('record-payment');
  for (const type of ['BALANCE', 'INSTALMENT']) {
    assert.equal(await accountPayments.locator(`option[value="${type}"]`).isDisabled(), !baseline);
  }
  if (baseline) {
    await savePayment(accounts, { type: 'BALANCE', amount: '100', receipt: `P31-REJECT-${mainTrip}` });
    await accounts.getByRole('alert').filter({ hasText: 'Confirm the group before collecting a balance' }).waitFor();
    assert.equal(await field(accountPayments, 'Amount (MYR)').inputValue(), '100');
    console.log('OBSERVED Accounts could select Balance and Instalment too early; Oracle rejected the attempted balance.');
  } else {
    await nextAction(accounts, 'Issue the invoice');
    await accounts.getByText('Balance opens after Operations confirms the departure.', { exact: true }).waitFor();
    await accounts.getByText('Instalment opens after Manager approval.', { exact: true }).waitFor();
  }
  assert.equal(await accounts.getByTestId('approve-plan').count(), 0);
  const invoice = accounts.getByTestId('issue-invoice');
  await field(invoice, 'Invoice number').fill(`P31-INV-${mainTrip}`);
  await field(invoice, 'Issue date').fill('2031-10-21');
  await field(invoice, 'Terms version').fill('P31-DEMO');
  await button(invoice, 'Issue invoice').click();
  if (!baseline) {
    await dialog(accounts).getByText(/2,100\.00/).waitFor();
    await button(dialog(accounts), 'Go back').click();
    assert.equal(await field(invoice, 'Invoice number').inputValue(), `P31-INV-${mainTrip}`);
    await button(invoice, 'Issue invoice').click();
    await button(dialog(accounts), 'Confirm action').click();
  }
  await notice(accounts, 'Invoice issued');
  await accounts.waitForURL('**/invoice');
  await accounts.getByText(initial, { exact: true }).waitFor();
  if (baseline) console.log('OBSERVED invoice issuance committed immediately with no confirmation.');
  console.log(`PASS A02 Accounts #${booking.id}: issued the MYR 2,100 invoice with the deposit receipt.`);

  const ops = await open('ops');
  await findBooking(ops, booking.id);
  await state(ops, booking, { paid: '300.00', due: '1800.00', invoice: true, receipts: confirmed });
  assert.equal(await ops.getByTestId('record-payment').count(), 0);
  assert.equal(await ops.getByTestId('approve-plan').count(), 0);
  if (baseline) {
    await ops.goto(`${base}/departures#departure-${mainTrip}`);
  } else {
    await nextAction(ops, 'Confirm the departure');
    await ops.getByRole('region', { name: 'Next actions' }).getByRole('link', { name: 'Confirm the departure' }).click();
  }
  const trip = ops.locator(`#departure-${mainTrip}`);
  await trip.getByLabel('Tour leader').selectOption('2');
  await button(trip, 'Confirm departure').click();
  await notice(ops, 'Departure confirmed');
  await findBooking(ops, booking.id);
  for (const [name, suffix] of [[booking.name, 'A'], ['Bo Sample', 'B']]) {
    const passenger = ops.locator('#insurance tbody tr').filter({ hasText: name });
    await field(passenger, 'Policy number').fill(`P31-POL-${mainTrip}-${suffix}`);
    await button(passenger, 'Link policy').click();
    await notice(ops, 'Insurance linked');
    await button(passenger, 'Verify policy').click();
    await notice(ops, 'Passenger insurance verified');
  }
  assert.equal(await ops.getByTestId('documents-ready').innerText(), 'Documents ready');
  console.log(`PASS A03 Operations #${booking.id}: same invoice and receipts; group confirmed and both policies verified.`);

  const manager = await open('manager');
  await findBooking(manager, booking.id);
  await state(manager, booking, { paid: '300.00', due: '1800.00', invoice: true, receipts: confirmed });
  await nextAction(manager, 'Review an instalment arrangement');
  const plan = manager.getByTestId('approve-plan');
  await field(plan, 'Approval date').fill('2031-10-22');
  await field(plan, 'First monthly due date').fill('2031-10-25');
  await field(plan, 'Number of instalments').fill('2');
  await field(plan, 'Plan amount (MYR)').fill('500');
  await button(plan, 'Approve plan').click();
  if (!baseline) await button(dialog(manager), 'Confirm action').click();
  await notice(manager, 'Instalment plan approved');
  await manager.locator('#instalments').getByText('Nico Example').waitFor();
  assert.equal(await plan.count(), 0);
  console.log(`PASS A04 Manager #${booking.id}: approved MYR 500 in two instalments; no approval control after approval.`);

  await findBooking(accounts, booking.id);
  await state(accounts, booking, { paid: '300.00', due: '1800.00', invoice: true, receipts: confirmed });
  for (const type of ['BALANCE', 'INSTALMENT']) assert.equal(await accountPayments.locator(`option[value="${type}"]`).isEnabled(), true);
  const instalment = `P31-INST-${mainTrip}`;
  const balance = `P31-BAL-${mainTrip}`;
  await savePayment(accounts, { type: 'INSTALMENT', date: '2031-10-25', amount: '200', receipt: instalment });
  await notice(accounts, 'was recorded');
  confirmed.push([instalment, '200.00', 'Confirmed']);
  await savePayment(accounts, { type: 'BALANCE', date: '2031-10-26', amount: '400', receipt: balance, status: 'PENDING' });
  await notice(accounts, 'was recorded');
  await state(accounts, booking, { paid: '500.00', due: '1600.00', invoice: true, receipts: [...confirmed, [balance, '400.00', 'Pending']], pending: 1 });
  await nextAction(accounts, 'Resolve pending receipts');
  await button(accounts.locator('form[action$="/resolve"]'), 'Resolve payment').click();
  await notice(accounts, 'Pending payment resolved');
  confirmed.push([balance, '400.00', 'Confirmed']);
  await state(accounts, booking, { paid: '900.00', due: '1200.00', invoice: true, receipts: confirmed });
  console.log(`PASS A05 Accounts #${booking.id}: pending receipt excluded until confirmed; MYR 900 paid and 1,200 due.`);

  const mobile = await open('sales', true);
  await findBooking(mobile, booking.id);
  await state(mobile, booking, { paid: '900.00', due: '1200.00', invoice: true, receipts: confirmed });
  const viewport = await mobile.locator('#payments .table-scroll').evaluate((node) => ({
    pageFits: document.documentElement.scrollWidth <= innerWidth,
    paymentHistoryFits: node.scrollWidth <= node.clientWidth,
  }));
  assert.equal(viewport.pageFits, true);
  assert.equal(viewport.paymentHistoryFits, !baseline);
  if (output && !baseline) await mobile.screenshot({ path: `${output}/phase31-mobile.png` });
  console.log(baseline ? 'OBSERVED mobile needed horizontal scrolling to read payment rows.' : 'PASS A06 Sales mobile: three receipts and balances are readable without horizontal table scrolling.');

  const refund = await create(sales, refundTrip, 1);
  const refundDeposit = `P31-DEP-${refundTrip}`;
  const refundReceipts = [[refundDeposit, '500.00', 'Confirmed']];
  await savePayment(sales, { amount: '500', receipt: refundDeposit });
  await notice(sales, 'was recorded');
  await findBooking(accounts, refund.id);
  await state(accounts, refund, { paid: '500.00', due: '500.00', receipts: refundReceipts });
  const cancel = accounts.getByTestId('cancel-booking');
  await field(cancel, 'Cancellation date').fill('2031-11-03');
  await button(cancel, 'Assess and cancel booking').click();
  await button(dialog(accounts), 'Go back').click();
  assert.equal(await field(cancel, 'Cancellation date').inputValue(), '2031-11-03');
  await button(cancel, 'Assess and cancel booking').click();
  await button(dialog(accounts), 'Confirm action').click();
  await notice(accounts, 'Booking cancelled');
  await state(accounts, refund, { status: 'Cancelled', paid: '500.00', due: '0.00', receipts: refundReceipts });
  assert.equal(onlyAmount(await accounts.getByTestId('assessed-charge').innerText()), '100.00');
  assert.equal(onlyAmount(await accounts.getByTestId('refundable-amount').innerText()), '400.00');
  await nextAction(accounts, 'Record the refund');
  const record = accounts.getByTestId('record-refund');
  for (const amount of ['401', '390']) {
    await field(record, 'Actual amount (MYR)').fill(amount);
    await field(record, 'Refund date').fill('2031-11-04');
    await field(record, 'Refund letter number').fill(`P31-REF-${refundTrip}`);
    await button(record, 'Record refund').click();
    await button(dialog(accounts), 'Confirm action').click();
    if (amount === '401') {
      await record.getByRole('alert').filter({ hasText: 'an amount within the balance' }).waitFor();
      assert.equal(await field(record, 'Actual amount (MYR)').inputValue(), amount);
    }
  }
  await notice(accounts, 'Actual refund and letter recorded');
  assert.equal(onlyAmount(await accounts.getByTestId('actual-refund').innerText()), '390.00');
  assert.equal(await record.count(), 0);
  await findBooking(sales, refund.id);
  await state(sales, refund, { status: 'Cancelled', paid: '500.00', due: '0.00', receipts: refundReceipts });
  assert.equal(onlyAmount(await sales.getByTestId('actual-refund').innerText()), '390.00');
  assert.equal(await sales.getByTestId('record-refund').count(), 0);
  console.log(`PASS A07 Separate refund #${refund.id}: MYR 100 charge, 400 refundable, 390 disbursed; rejected 401 and released the seat.`);
  assert.deepEqual(errors, []);
  if (output) await writeFile(`${output}/fixtures.json`, JSON.stringify({ booking, refund }) + '\n');
} finally {
  await browser.close();
}
