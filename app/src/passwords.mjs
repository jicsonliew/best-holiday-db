import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify(scrypt);
const saltBytes = 16;
const keyBytes = 32;
const options = { N: 32768, r: 8, p: 1, maxmem: 64 * 1024 * 1024 };
const dummy = Buffer.alloc(saltBytes);

export async function hashPassword(password) {
  const salt = randomBytes(saltBytes);
  const hash = await derive(password, salt, keyBytes, options);
  return `scrypt$${salt.toString('hex')}$${hash.toString('hex')}`;
}

export async function verifyPassword(password, storedHash) {
  const match = /^scrypt\$([a-f0-9]{32})\$([a-f0-9]{64})$/.exec(storedHash || '');
  const salt = match ? Buffer.from(match[1], 'hex') : dummy;
  const expected = match ? Buffer.from(match[2], 'hex') : Buffer.alloc(keyBytes);
  const actual = await derive(password, salt, keyBytes, options);
  const equals = timingSafeEqual(actual, expected);
  return Boolean(match && equals);
}
