import { createInterface } from 'node:readline/promises';
import { authenticator } from 'otplib';
import { closePool, query } from '../db/pool.js';
import { provisionInitialTotp } from '../services/adminService.js';

async function main() {
  const username = process.argv[2]?.toLowerCase();
  if (!/^[a-z0-9_.-]{3,32}$/.test(username ?? '') || !process.stdin.isTTY || !process.stdout.isTTY) {
    throw new Error('Uzycie w prywatnym terminalu: node src/cli/enroll-admin-mfa.js NAZWA_ADMINA');
  }

  const result = await query('SELECT is_active, totp_enabled FROM admins WHERE username = $1', [username]);
  const account = result.rows[0];
  if (!account?.is_active || account.totp_enabled) {
    throw new Error('Konto musi byc aktywne i bez skonfigurowanego MFA');
  }

  const secret = authenticator.generateSecret();
  console.log('Dodaj konto D01i Tweakz w aplikacji TOTP (tryb czasowy).');
  console.log('Klucz konfiguracji: %s', secret);
  const terminal = createInterface({ input: process.stdin, output: process.stdout });
  try {
    const code = await terminal.question('Wpisz aktualny kod z aplikacji: ');
    const { recoveryCodes } = await provisionInitialTotp(username, secret, code.trim());
    console.log('MFA aktywne. Zapisz jednorazowe kody odzyskiwania:');
    for (const recoveryCode of recoveryCodes) console.log(recoveryCode);
  } finally {
    terminal.close();
  }
}

try {
  await main();
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  await closePool();
}
