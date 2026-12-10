import { PublicError } from './inputs.mjs';

const submissions = new Map();
const lifetime = 8 * 60 * 60 * 1000;

// One local server owns the session and its completed submissions. Failed operations may be retried.
export async function submitOnce(req, res, action, flash) {
  const token = req.body._submission;
  if (typeof token !== 'string' || !/^[a-f\d]{48}$/.test(token)) {
    throw new PublicError(422, 'Open a fresh form before submitting.');
  }
  const key = `${req.sessionID}:${req.path}:${token}`;
  const now = Date.now();
  for (const [entry, submission] of submissions) {
    if (submission.result && submission.expires <= now) submissions.delete(entry);
  }
  const existing = submissions.get(key);
  if (existing?.result) return flash(req, res, ...existing.result);
  if (existing) throw new PublicError(409, 'This submission is already being processed.');
  submissions.set(key, {});
  try {
    const result = await action();
    submissions.set(key, { result, expires: now + lifetime });
    return flash(req, res, ...result);
  } catch (error) {
    submissions.delete(key);
    throw error;
  }
}
