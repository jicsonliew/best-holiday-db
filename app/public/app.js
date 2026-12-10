async function findCustomers(picker) {
  const term = picker.querySelector('[data-customer-term]').value.trim();
  const select = picker.querySelector('[data-customer-results]');
  const status = picker.querySelector('[data-customer-status]');
  const button = picker.querySelector('[data-find-customer]');
  if (!term) {
    status.textContent = 'Enter a customer name, passport or ID.';
    return;
  }
  button.disabled = true;
  status.textContent = 'Searching…';
  try {
    const response = await fetch(`/api/customers?q=${encodeURIComponent(term)}`);
    const result = await response.json();
    if (!response.ok) throw new Error(result.message);
    select.replaceChildren(new Option('Choose a customer', ''));
    for (const customer of result) {
      select.add(new Option(`${customer.customer_name} · #${customer.customer_id}`, customer.customer_id));
    }
    if (result.length === 1) select.selectedIndex = 1;
    status.textContent = result.length ? `${result.length} match${result.length === 1 ? '' : 'es'} found.` : 'No matching customer.';
  } catch (error) {
    status.textContent = error.message || 'Customer search could not be completed.';
  } finally {
    button.disabled = false;
  }
}

document.addEventListener('click', (event) => {
  const find = event.target.closest('[data-find-customer]');
  if (find) findCustomers(find.closest('[data-customer-picker]'));
  if (event.target.closest('[data-add-passenger]')) {
    const node = document.querySelector('#passenger-template').content.cloneNode(true);
    const first = node.querySelector('[data-customer-term]');
    document.querySelector('#passenger-list').append(node);
    first.focus();
  }
  const remove = event.target.closest('[data-remove-passenger]');
  if (remove) {
    remove.closest('[data-passenger]').remove();
    document.querySelector('[data-add-passenger]').focus();
  }
});
document.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' && event.target.matches('[data-customer-term]')) {
    event.preventDefault();
    findCustomers(event.target.closest('[data-customer-picker]'));
  }
});

document.addEventListener('click', (event) => {
  if (event.target.closest('[data-print]')) window.print();
});

const bookingForm = document.querySelector('#new-booking');
const review = document.querySelector('#booking-review');
const formatMYR = new Intl.NumberFormat('en-MY', { style: 'currency', currency: 'MYR' });

function reviewBooking() {
  if (!bookingForm.reportValidity()) return;
  const departure = bookingForm.elements.departure.selectedOptions[0];
  const facts = review.querySelector('[data-review-facts]');
  const lead = bookingForm.elements.lead.selectedOptions[0];
  review.querySelector('[data-review-trip]').textContent = departure.textContent;
  facts.replaceChildren();
  const addFact = (label, value) => {
    const row = document.createElement('div');
    const title = document.createElement('dt');
    const detail = document.createElement('dd');
    title.textContent = label;
    detail.textContent = value;
    row.append(title, detail);
    facts.append(row);
  };
  addFact('Lead customer', lead.textContent);
  addFact('Booking date', bookingForm.elements.bookedOn.value);
  addFact('Booking source', bookingForm.elements.agent.selectedOptions[0].textContent);
  let estimate = 0;
  for (const entry of bookingForm.querySelectorAll('[data-passenger]')) {
    const selected = entry.querySelector('[name="passenger"]').selectedOptions[0];
    const room = entry.querySelector('[name="room"]').selectedOptions[0];
    const price = Number(departure.dataset.price) + Number(room.dataset.charge);
    estimate += price;
    addFact(selected.textContent, room.dataset.room + (departure.dataset.price ? ' · ' + formatMYR.format(price) : ''));
  }
  if (departure.dataset.price) addFact('Estimated tour total', formatMYR.format(estimate));
  review.showModal();
}

if (bookingForm) {
  bookingForm.querySelector('[data-review-booking]').addEventListener('click', reviewBooking);
  review.querySelector('[data-close-review]').addEventListener('click', () => review.close());
  const filter = bookingForm.querySelector('[data-package-filter]');
  const departure = bookingForm.elements.departure;
  if (departure.value) filter.value = departure.selectedOptions[0].dataset.package;
  function filterDepartures() {
    for (const option of departure.options) {
      option.hidden = Boolean(option.value && filter.value && option.dataset.package !== filter.value);
      option.disabled = option.hidden;
    }
    if (departure.selectedOptions[0]?.hidden) departure.value = '';
  }
  filter.addEventListener('change', filterDepartures);
  filterDepartures();
}

const confirmation = document.querySelector('#action-confirmation');
function confirmAction(message) {
  confirmation.querySelector('[data-confirmation-message]').textContent = message;
  confirmation.returnValue = 'edit';
  confirmation.showModal();
  return new Promise((resolve) => {
    confirmation.addEventListener('close', () => resolve(confirmation.returnValue === 'confirm'), { once: true });
  });
}

const pendingForms = new WeakSet();
document.addEventListener('submit', async (event) => {
  const form = event.target;
  if (!form.closest('.workspace .page') || form.getAttribute('method')?.toLowerCase() !== 'post') return;
  event.preventDefault();
  if (pendingForms.has(form)) return;
  if (form === bookingForm && !review.open) {
    reviewBooking();
    return;
  }
  pendingForms.add(form);
  try {
    const submitter = event.submitter;
    const body = new URLSearchParams(new FormData(form, submitter));
    if (form.dataset.confirm) {
      const amount = form.dataset.confirmAmount && body.get(form.dataset.confirmAmount);
      const message = amount ? `${form.dataset.confirm} Amount entered: ${formatMYR.format(Number(amount))}.` : form.dataset.confirm;
      if (!await confirmAction(message)) return;
    }
    const oldLabel = submitter?.textContent;
    const previousError = form.querySelector('[data-form-error]');
    if (previousError) previousError.remove();
    if (submitter) {
      submitter.disabled = true;
      submitter.textContent = 'Saving…';
    }
    form.setAttribute('aria-busy', 'true');
    try {
      const response = await fetch(form.getAttribute('action'), { method: 'POST', body, headers: { 'X-BH-Form': '1' } });
      const result = await response.json();
      if (!response.ok) throw new Error(result.message);
      if (typeof result.redirect !== 'string' || !/^\/(?!\/)/.test(result.redirect)) throw new Error('Refresh to check whether the action was saved.');
      const target = new URL(result.redirect, window.location.origin);
      if (target.pathname === window.location.pathname && target.search === window.location.search) {
        window.history.replaceState(null, '', target);
        window.location.reload();
      } else {
        window.location.assign(target);
      }
      return;
    } catch (error) {
      if (form === bookingForm && review.open) review.close();
      const alert = document.createElement('p');
      alert.className = 'error-note span-two';
      alert.dataset.formError = '';
      alert.setAttribute('role', 'alert');
      alert.tabIndex = -1;
      alert.textContent = error instanceof TypeError || error instanceof SyntaxError
        ? 'Could not reach the workspace. Check the connection and try again.' : error.message;
      // Inline forms inside a table can place the alert beside the input for faster correction.
      form.prepend(alert);
      alert.focus();
      if (submitter) {
        submitter.disabled = false;
        submitter.textContent = oldLabel;
      }
      form.removeAttribute('aria-busy');
    }
  } finally {
    pendingForms.delete(form);
  }
});

for (const widget of document.querySelectorAll('[data-table-search]')) {
  const input = widget.querySelector('input');
  const rows = [...document.querySelectorAll(`#${widget.dataset.tableSearch} tbody tr[data-search-row]`)];
  const status = widget.querySelector('[aria-live]');
  const filter = () => {
    const term = input.value.trim().toLowerCase();
    let shown = 0;
    for (const row of rows) {
      row.hidden = !row.textContent.toLowerCase().includes(term);
      if (!row.hidden) shown++;
    }
    status.textContent = term ? `${shown} matching ${shown === 1 ? 'row' : 'rows'}` : '';
  };
  input.addEventListener('input', filter);
  filter();
}

function showLinkedDetails() {
  const hash = window.location.hash.slice(1);
  const selected = document.getElementById(hash);
  if (selected?.matches('details')) selected.open = true;
}
window.addEventListener('hashchange', showLinkedDetails);
showLinkedDetails();
