const { pool } = require('../config/db');
const { createAccount } = require('./create-account');

const accounts = [
  { name: 'Owner', email: 'owner@majubersama.com', roles: ['superadmin', 'owner'] },
  { name: 'Admin', email: 'admin@majubersama.com', roles: ['administrator', 'admin'] },
];

async function seedAccounts() {
  for (const { name, email, roles } of accounts) {
    try {
      const password = await createAccount(name, email, roles[0]);
      console.log(`${name} dibuat — ${email} | Kata sandi: ${password}`);
    } catch (error) {
      if (error.code !== 'ER_DUP_ENTRY') throw error;
      const [[existing]] = await pool.execute(
        'SELECT role, is_active, deleted_at FROM users WHERE email = ?',
        [email]
      );
      if (!existing) throw error;
      if (!roles.includes(existing.role) || !existing.is_active || existing.deleted_at) {
        console.error(`${email} dilewati karena peran atau status akun berbeda. Periksa akun yang terdaftar.`);
        process.exitCode = 1;
      } else {
        console.log(`${email} sudah terdaftar sebagai ${name} dan aktif.`);
      }
    }
  }
}

seedAccounts()
  .catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
