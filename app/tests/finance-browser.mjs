import assert from 'node:assert/strict';
import { base, launchBrowser, signIn, onlyAmount } from './browser-support.mjs';

const booking = process.env.BH_TEST_BOOKING;
const departure = process.env.BH_TEST_DEPARTURE;
if (![booking, departure].every((value) => /^[1-9]\d*$/.test(value || ''))) {
  throw new Error('Set BH_TEST_BOOKING and BH_TEST_DEPARTURE from the successful booking browser test.');
}
const bookingPath = `${base}/bookings/${booking}`;
const operationsPath = `${bookingPath}/operations`;
const browser = await launchBrowser();
const errors = [];
const start = async (username) => {
  const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await signIn(context, username);
  page.on('pageerror', (error) => errors.push(error.name));
  return page;
};
const notice = (page, message) => page.getByRole('status').filter({ hasText: message }).waitFor();
const field = (form, label, value) => form.getByLabel(label, { exact: true }).fill(value);

try {
  const manager = await start('demo_manager');
  await manager.getByRole('link', { name: 'Instalment review', exact: true }).click();
  await manager.getByRole('link', { name: `Review booking #${booking}` }).click();
  const plan = manager.getByTestId('approve-plan');
  await field(plan, 'Approval date', '2031-10-21');
  await field(plan, 'First monthly due date', '2031-10-25');
  await field(plan, 'Number of instalments', '2');
  await field(plan, 'Plan amount (MYR)', '500');
  await plan.getByRole('button', { name: 'Approve plan' }).click();
  await manager.getByRole('dialog', { name: 'Confirm action' }).getByRole('button', { name: 'Confirm action' }).click();
  await notice(manager, 'Instalment plan approved.');
  await manager.getByText('Nico Example', { exact: true }).last().waitFor();

  await manager.getByRole('link', { name: 'Departures', exact: true }).click();
  const group = manager.locator(`#departure-${departure}`);
  await group.locator(':scope > summary').click();
  await group.getByLabel('Tour leader').selectOption('2');
  await group.getByRole('button', { name: 'Confirm departure' }).click();
  await notice(manager, 'Departure confirmed and leader assignment saved.');
  console.log('PASS B07: Manager approved the MYR 500 monthly plan and confirmed the group with a leader.');

  const ops = await start('demo_ops');
  await ops.goto(operationsPath);
  await ops.getByTestId('documents-ready').filter({ hasText: 'awaiting clearance' }).waitFor();
  for (const [name, suffix] of [['Fictional Browser Guest','A'], ['Bo Sample','B']]) {
    const passenger = ops.locator('#insurance').getByRole('row').filter({ hasText: name });
    await passenger.getByLabel('Policy number').fill(`P3-POL-${departure}-${suffix}`);
    await passenger.getByRole('button', { name: 'Link policy' }).click();
    await notice(ops, 'Insurance linked to the passenger.');
    if (suffix === 'A') {
      await passenger.getByText('Add covered family member', { exact: true }).click();
      await passenger.getByLabel('Family member name').fill('Fictional Covered Relative');
      await passenger.getByLabel('Relationship Optional').fill('Child');
      await passenger.getByLabel('Family passport Optional').fill(`P3-FAM-${departure}`);
      await passenger.getByRole('button', { name: 'Add family member' }).click();
      await notice(ops, 'Family member linked');
      await passenger.getByText('Fictional Covered Relative', { exact: true }).waitFor();
    }
    await passenger.getByRole('button', { name: 'Verify policy' }).click();
    await notice(ops, 'Passenger insurance verified.');
  }
  assert.equal(await ops.getByTestId('documents-ready').innerText(), 'Documents ready');
  console.log('PASS B08: Operations linked and verified insurance for the exact two passengers and added a covered relative to one policy.');

  const account = await start('demo_accounts');
  await account.goto(operationsPath);
  const invoice = account.getByTestId('issue-invoice');
  await field(invoice, 'Invoice number', `P3-INV-${departure}`);
  await field(invoice, 'Issue date', '2031-10-21');
  await field(invoice, 'Terms version', 'DEMO-P3-V1');
  await invoice.getByRole('button', { name: 'Issue invoice' }).click();
  await account.getByRole('dialog', { name: 'Confirm action' }).getByRole('button', { name: 'Confirm action' }).click();
  await notice(account, 'Invoice issued.');
  assert.ok(account.url().endsWith('/invoice'));
  await account.getByText('BH801', { exact: true }).waitFor();
  await account.getByText('BH802', { exact: true }).waitFor();
  await account.getByText(`P3-DEP-${departure}`, { exact: true }).waitFor();
  console.log('PASS B09: Accounts issued the invoice and viewed both flight lines and the deposit receipt.');

  await account.goto(bookingPath);
  const payment = account.getByTestId('record-payment');
  await payment.getByLabel('Payment type').selectOption('INSTALMENT');
  await field(payment, 'Payment date', '2031-10-25');
  await field(payment, 'Amount (MYR)', '200');
  await field(payment, 'Receipt number', `P3-INST-${departure}`);
  await payment.getByRole('button', { name: 'Save payment' }).click();
  await notice(account, 'was recorded.');
  await payment.getByLabel('Payment type').selectOption('BALANCE');
  await payment.getByLabel('Payment status').selectOption('PENDING');
  await field(payment, 'Payment date', '2031-10-26');
  await field(payment, 'Amount (MYR)', '400');
  await payment.getByRole('button', { name: 'Save payment' }).click();
  await notice(account, 'was recorded.');
  assert.equal(onlyAmount(await account.getByTestId('confirmed-paid').innerText()), '500.00');
  await account.goto(operationsPath);
  const pending = account.locator('form[action$="/resolve"]');
  await field(pending, 'Receipt number', `P3-BAL-${departure}`);
  await pending.getByRole('button', { name: 'Resolve payment' }).click();
  await notice(account, 'Pending payment resolved.');
  await account.goto(bookingPath);
  assert.equal(onlyAmount(await account.getByTestId('confirmed-paid').innerText()), '900.00');
  assert.equal(onlyAmount(await account.getByTestId('outstanding').innerText()), '1100.00');
  console.log('PASS B10: Later instalment and pending balance resolved, MYR 900 paid and MYR 1100 due.');

  await account.goto(operationsPath);
  const cancel = account.getByTestId('cancel-booking');
  await field(cancel, 'Cancellation date', '2031-11-03');
  await field(cancel, 'Reason Optional', 'Fictional browser verification');
  await cancel.getByRole('button', { name: 'Assess and cancel booking' }).click();
  const confirmation = account.getByRole('dialog', { name: 'Confirm action' });
  await confirmation.getByRole('button', { name: 'Go back' }).click();
  assert.equal(await cancel.getByLabel('Cancellation date').inputValue(), '2031-11-03');
  await cancel.getByRole('button', { name: 'Assess and cancel booking' }).click();
  await confirmation.getByRole('button', { name: 'Confirm action' }).click();
  await notice(account, 'Booking cancelled.');
  assert.equal(onlyAmount(await account.getByTestId('assessed-charge').innerText()), '180.00');
  assert.equal(onlyAmount(await account.getByTestId('refundable-amount').innerText()), '720.00');
  console.log('PASS B11: Oracle assessed MYR 180 charge and MYR 720 refundable.');

  const fillRefund = async (amount, letter) => {
    const form = account.getByTestId('record-refund');
    await field(form, 'Actual amount (MYR)', amount);
    await field(form, 'Refund date', '2031-11-04');
    await field(form, 'Refund letter number', letter);
    await form.getByRole('button', { name: 'Record refund' }).click();
    await confirmation.getByRole('button', { name: 'Confirm action' }).click();
  };
  await fillRefund('721', `P3-REF-OVER-${departure}`);
  await account.getByRole('alert').filter({ hasText: 'an amount within the balance' }).waitFor();
  assert.equal(await account.getByTestId('record-refund').getByLabel('Actual amount (MYR)').inputValue(), '721');
  assert.equal(await account.getByTestId('record-refund').getByLabel('Refund letter number').inputValue(), `P3-REF-OVER-${departure}`);
  await fillRefund('700', `P3-REF-${departure}`);
  await notice(account, 'Actual refund and letter recorded.');
  assert.equal(onlyAmount(await account.getByTestId('actual-refund').innerText()), '700.00');

  await account.getByRole('navigation', { name: 'Primary' }).getByRole('link', { name: 'Payments', exact: true }).click();
  await account.getByLabel('Find payment').fill(`P3-DEP-${departure}`);
  await account.getByRole('button', { name: 'Search', exact: true }).click();
  assert.equal(await account.locator('tbody tr').count(), 1);
  await account.getByRole('row').filter({ hasText: `P3-DEP-${departure}` }).waitFor();
  console.log('PASS B16: Receipt search returns the confirmed Oracle payment once.');
  await account.getByRole('link', { name: 'Reports', exact: true }).click();
  await account.getByRole('heading', { name: 'Group decisions to confirm' }).waitFor();
  const refundRow = account.getByRole('row').filter({ hasText: `P3-REF-${departure}` });
  assert.equal(await refundRow.count(), 1);
  assert.match(await refundRow.innerText(), /180\.00.*720\.00.*700\.00/s);
  assert.deepEqual(errors, []);
  console.log('PASS B12: Browser displayed the rejected excess refund, actual MYR 700 disbursement, and all three policy decisions.');
} finally {
  await browser.close();
}
