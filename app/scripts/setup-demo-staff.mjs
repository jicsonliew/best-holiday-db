import { readFile, writeFile } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import { parseArgs } from 'node:util';
import oracledb from 'oracledb';
import { hashPassword } from '../src/passwords.mjs';

const demoFile = new URL('../.demo-staff.json', import.meta.url);
const roster = new Map([['demo_sales', 1], ['demo_ops', 2], ['demo_accounts', 3], ['demo_manager', 4]]);

async function localPasswords() {
  try {
    const accounts = JSON.parse(await readFile(demoFile, 'utf8'));
    for (const username of roster.keys()) {
      if (typeof accounts[username] !== 'string' || accounts[username].length < 16) throw new Error('Invalid local demo file.');
    }
    return accounts;
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    const accounts = Object.fromEntries([...roster.keys()].map((username) => [
      username, `BH-${randomBytes(15).toString('base64url')}`,
    ]));
    await writeFile(demoFile, JSON.stringify(accounts, null, 2) + '\n', { mode: 0o600, flag: 'wx' });
    return accounts;
  }
}

async function install() {
  const { values } = parseArgs({ options: { 'owner-password-file': { type: 'string' } } });
  if (!values['owner-password-file']) {
    console.error('Usage: npm run demo:staff -- --owner-password-file /path/to/private-owner-password');
    process.exitCode = 1;
    return;
  }
  const password = (await readFile(values['owner-password-file'], 'utf8')).trim();
  const connection = await oracledb.getConnection({
    user: 'BEST_HOLIDAY', password, connectString: '127.0.0.1:1521/FREEPDB1',
  });
  try {
    const accounts = await localPasswords();
    for (const [username, staffId] of roster) {
      const result = await connection.execute(
        'update staff set password_hash = :hash where staff_id = :staffId and username = :username',
        { hash: await hashPassword(accounts[username]), username, staffId },
      );
      if (result.rowsAffected !== 1) throw new Error('Expected fictional staff roster not found.');
    }
    await connection.commit();
    console.log('Provisioned four fictional staff logins. Passwords are in the private app/.demo-staff.json file.');
  } finally {
    await connection.close();
  }
}

install().catch((error) => {
  console.error(`Demo staff provision did not complete (${error.code || 'configuration error'}).`);
  process.exitCode = 1;
});
