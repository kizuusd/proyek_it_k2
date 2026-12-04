const { randomBytes } = require('node:crypto');
const bcrypt = require('bcryptjs');
const { pool } = require('../config/db');

async function createAccount(name, email, role) {
  const password = randomBytes(18).toString('base64url');
  const passwordHash = await bcrypt.hash(password, 12);
  await pool.execute(
    'INSERT INTO users (name, email, password, role, is_active) VALUES (?, ?, ?, ?, 1)',
    [name, email, passwordHash, role]
  );
  return password;
}

module.exports = { createAccount };
