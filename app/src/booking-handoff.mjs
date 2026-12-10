export function bookingHandoff(booking, payments, operations, role) {
  const { plan, cancellation, readiness } = operations;
  const accounts = ['ACCOUNTS', 'MANAGER'].includes(role);
  const ops = ['OPERATIONS', 'MANAGER'].includes(role);
  const sales = ['SALES', 'MANAGER'].includes(role);
  const active = ['PENDING', 'CONFIRMED'].includes(booking.booking_status)
    && ['OPEN', 'CONFIRMED'].includes(booking.departure_status);
  const confirmed = booking.booking_status === 'CONFIRMED';
  const groupConfirmed = booking.departure_status === 'CONFIRMED';
  const pending = payments.filter((payment) => payment.payment_status === 'PENDING');
  const planReview = active && !plan && booking.outstanding_balance > 0;
  const pay = active && (accounts || sales);
  const balanceBlocked = !confirmed ? 'Balance opens after a deposit is confirmed.'
    : !groupConfirmed ? 'Balance opens after Operations confirms the departure.' : null;
  const instalmentBlocked = !confirmed ? 'Instalment opens after a deposit is confirmed.'
    : !plan ? 'Instalment opens after Manager approval.' : null;
  const trip = `/departures#departure-${booking.departure_id}`;
  const actions = [];
  const add = (owner, label, detail, href) => actions.push({ owner, label, detail, href });

  if (cancellation) {
    if (!cancellation.refund_id && cancellation.refundable_amount > 0) {
      add('Accounts', 'Record the refund', 'Use the assessed refundable amount and the refund letter reference.', accounts ? '#refund-form' : null);
    }
  } else if (active) {
    if (pending.length) {
      add('Accounts', 'Resolve pending receipts', 'Pending amounts are excluded from confirmed paid and the balance.', accounts ? '#pending-receipts' : null);
    }
    if (!confirmed && !pending.some((payment) => payment.payment_type === 'DEPOSIT')) {
      add('Sales', 'Record the deposit', 'A confirmed deposit changes the booking to Confirmed.', pay ? '#payment-form' : null);
    }
    if (confirmed && !booking.invoice_no) {
      add('Sales or Accounts', 'Issue the invoice', 'Review the total before it is fixed at issuance.', pay ? '#invoice' : null);
    }
    if (!groupConfirmed) {
      if (booking.group_minimum_met === 'Y') {
        add('Operations', 'Confirm the departure', 'The group minimum has been reached. Check the tour leader requirement.', ops ? trip : null);
      } else {
        add('Operations', 'Check group size', 'The departure is open and still needs more confirmed travellers.', trip);
      }
    }
    if (readiness && readiness.verified_count < readiness.passenger_count) {
      add('Operations', 'Verify passenger insurance', 'Link and verify a policy for each traveller.', ops ? '#insurance' : null);
    }
    if (planReview && role === 'MANAGER') {
      add('Manager', 'Review an instalment arrangement', 'Use this only when the customer has requested monthly payments.', '#instalments');
    }
    if (confirmed && groupConfirmed && booking.outstanding_balance > 0) {
      add('Accounts', 'Record the remaining payment', 'Check any pending receipts before recording another payment.', accounts ? '#payment-form' : null);
    }
  }
  // Start with the actions the signed-in role can take, then show who owns the other work.
  actions.sort((left, right) => Number(Boolean(right.href)) - Number(Boolean(left.href)));
  return { active, pending, planReview, pay, balanceBlocked, instalmentBlocked, trip, actions };
}
