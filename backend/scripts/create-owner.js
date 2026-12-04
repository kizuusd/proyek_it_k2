const { createAccount } = require('./create-account');
const { pool } = require('../config/db');

async function createOwner() {
  const email = (process.argv[2] || '').trim().toLowerCase();
  const name = process.argv[3]?.trim() || 'Owner';
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 255 || name.length > 255) {
    throw new Error('Gunakan: node scripts/create-owner.js <email> [nama]');
  }

  const password = await createAccount(name, email, 'superadmin');

  console.log('Akun Owner dibuat.');
  console.log('Email: ' + email);
  console.log('Kata sandi: ' + password);
}

createOwner()
  .catch((error) => {
    const message = error.code === 'ER_DUP_ENTRY' ? 'Email sudah terdaftar.' : error.message;
    console.error(message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
