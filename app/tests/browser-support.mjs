import { readFile } from 'node:fs/promises';
import { chromium } from 'playwright';

export const base = process.env.BH_APP_URL || 'http://127.0.0.1:3080';
export const accounts = JSON.parse(await readFile(new URL('../.demo-staff.json', import.meta.url), 'utf8'));

export function launchBrowser() {
  if (process.env.BH_CDP_URL) return chromium.connectOverCDP(process.env.BH_CDP_URL);
  return chromium.launch({
    executablePath: process.env.BH_CHROME || (process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : undefined),
    headless: true,
  });
}

export async function signIn(context, username, password = accounts[username]) {
  const page = await context.newPage();
  await page.goto(`${base}/login`);
  await page.getByLabel('Username').fill(username);
  await page.getByLabel('Password').fill(password);
  await Promise.all([page.waitForURL('**/bookings', { timeout: 15_000 }), page.getByRole('button', { name: 'Sign in' }).click()]);
  return page;
}

export function onlyAmount(value) {
  return value.replace(/[^\d.]/g, '');
}
