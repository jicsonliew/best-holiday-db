export class PublicError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function text(value, label, max, { optional = false } = {}) {
  if ((value === undefined || (typeof value === 'string' && value.trim() === '')) && optional) return null;
  if (typeof value !== 'string' || !value.trim() || [...value.trim()].length > max) {
    throw new PublicError(422, `Enter ${label} using at most ${max} characters.`);
  }
  return value.trim();
}

export function id(value, label, max = 9_999_999_999) {
  if (typeof value !== 'string' || !/^[1-9]\d{0,9}$/.test(value) || Number(value) > max) {
    throw new PublicError(422, `Choose a valid ${label}.`);
  }
  return Number(value);
}

export function date(value, label) {
  const valid = typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value);
  const parsed = valid ? new Date(`${value}T00:00:00Z`) : new Date(NaN);
  if (!valid || value.startsWith('0000') || Number.isNaN(parsed.valueOf()) || parsed.toISOString().slice(0, 10) !== value) {
    throw new PublicError(422, `Enter a valid ${label}.`);
  }
  return value;
}

export function money(value, label, { allowZero = false } = {}) {
  if (typeof value !== 'string' || !/^\d{1,10}(?:\.\d{1,2})?$/.test(value) || (!allowZero && Number(value) === 0)) {
    throw new PublicError(422, `Enter a valid MYR ${label} with up to two decimal places.`);
  }
  return Number(value);
}

export function choice(value, allowed, label) {
  if (!allowed.includes(value)) throw new PublicError(422, `Choose a valid ${label}.`);
  return value;
}

export function ids(values, label) {
  const entries = Array.isArray(values) ? values : [values];
  if (entries.length > 100) throw new PublicError(422, 'Enter up to 100 passengers per booking.');
  return entries.map((entry) => id(entry, label));
}
