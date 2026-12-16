const { offRoute } = require('./routeDistance');
const express = require('express');
const router = express.Router();
const { pool } = require('../config/db');
const { ensureUsersSchema, resolveActor, resolveAuthenticatedUser, isManagerRole } = require('./userRoutes');
const { ensureAttendanceSchema } = require('./attendanceRoutes');
const { ensureRouteSchema } = require('./routeRoutes');
const { ensureTransactionSchema } = require('./transactionRoutes');

async function ensureLocationTracksSchema() {
  await pool.query(`CREATE TABLE IF NOT EXISTS sales_breaks (
    sales_id BIGINT PRIMARY KEY,
    started_at DATETIME NOT NULL,
    used_seconds INT UNSIGNED NOT NULL DEFAULT 0,
    active TINYINT NOT NULL DEFAULT 1,
    FOREIGN KEY (sales_id) REFERENCES users(id) ON DELETE CASCADE
  ) ENGINE=InnoDB`);
  const [columns] = await pool.query('SHOW COLUMNS FROM sales_breaks');
  for (const [name, type] of Object.entries({
    used_seconds: 'INT UNSIGNED NOT NULL DEFAULT 0',
    active: 'TINYINT NOT NULL DEFAULT 1',
  })) {
    if (!columns.some(c => c.Field === name)) {
      await pool.query(`ALTER TABLE sales_breaks ADD COLUMN ${name} ${type}`);
    }
  }
  await pool.query(`
    CREATE TABLE IF NOT EXISTS location_tracks (
      id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
      sales_id BIGINT NOT NULL,
      latitude DECIMAL(10,7) NOT NULL,
      longitude DECIMAL(10,7) NOT NULL,
      accuracy DECIMAL(10,2) DEFAULT NULL,
      speed DECIMAL(10,2) DEFAULT NULL,
      is_mock_location TINYINT NOT NULL DEFAULT 0,
      recorded_at DATETIME NOT NULL,
      created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
      KEY idx_location_sales_recorded (sales_id, recorded_at, id),
      CONSTRAINT fk_location_sales_id FOREIGN KEY (sales_id) REFERENCES users (id)
        ON DELETE CASCADE ON UPDATE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  `);
  const [indexes] = await pool.query("SHOW INDEX FROM location_tracks WHERE Key_name = 'idx_location_sales_recorded'");
  if (indexes.length === 0) {
    try {
      await pool.query('ALTER TABLE location_tracks ADD INDEX idx_location_sales_recorded (sales_id, recorded_at, id)');
    } catch (error) {
      if (error.code !== 'ER_DUP_KEYNAME') throw error;
    }
  }
}

async function requireLocationSession(req, res, next) {
  res.set('Cache-Control', 'no-store');
  try {
    const actor = await resolveAuthenticatedUser(req);
    if (!actor) return res.status(401).json({ message: 'Silakan masuk kembali untuk menggunakan monitoring posisi.' });
    if (!actor.is_active || actor.membership_status !== 'aktif') {
      return res.status(403).json({ message: 'Monitoring posisi tersedia untuk akun aktif.' });
    }
    req.locationActor = actor;
    return next();
  } catch (error) {
    console.error('[monitoring] Gagal memeriksa sesi:', error);
    return res.status(500).json({ message: 'Gagal memeriksa sesi monitoring posisi.' });
  }
}

<<<<<<< HEAD
const dailyLimit = 3600;

async function dailyBreak(req, res) {
  const actor = req.locationActor;
  if (actor.role !== 'sales') return res.sendStatus(403);
  const change = req.method === 'PUT';
  if (change && typeof req.body?.active !== 'boolean') return res.sendStatus(400);
  let db;
  try {
    db = await pool.getConnection();
    await db.beginTransaction();
    // Lock the attendance first so simultaneous starts and checkout are serialized.
    const [[attendance]] = await db.query(
      `SELECT id FROM attendances WHERE sales_id = ? AND tanggal = CURDATE()
       AND checkin_at IS NOT NULL AND checkout_at IS NULL LIMIT 1 FOR UPDATE`, [actor.id]);
    if (!attendance) {
      await db.rollback();
      return res.status(409).json({ message: 'Istirahat hanya tersedia setelah check-in dan sebelum check-out.' });
    }
    const [[row]] = await db.query(
      `SELECT active, used_seconds, GREATEST(0, TIMESTAMPDIFF(SECOND, started_at, NOW())) AS elapsed
       FROM sales_breaks WHERE sales_id = ? AND DATE(started_at) = CURDATE() FOR UPDATE`, [actor.id]);
    let active = Boolean(row?.active);
    const used = Math.min(dailyLimit, Number(row?.used_seconds ?? 0) + (active ? Number(row.elapsed) : 0));
    if (change && req.body.active && used >= dailyLimit) {
      await db.rollback();
      return res.status(409).json({ message: 'Jatah istirahat hari ini sudah habis.' });
    }
    if (change && active !== req.body.active) {
      active = req.body.active;
      await db.query(
        `INSERT INTO sales_breaks (sales_id, started_at, used_seconds, active)
         VALUES (?, NOW(), ?, ?) ON DUPLICATE KEY UPDATE
         started_at = NOW(), used_seconds = ?, active = ?`, [actor.id, used, active, used, active]);
    }
    await db.commit();
    return res.json({ active: active && used < dailyLimit, remaining_seconds: dailyLimit - used,
      overdue: active && used >= dailyLimit });
  } catch (error) {
    if (db) await db.rollback();
    console.error('Gagal memproses istirahat', error);
    return res.status(500).json({ message: 'Gagal memproses istirahat.' });
  } finally {
    db?.release();
  }
}

router.get('/break', requireLocationSession, dailyBreak);
router.put('/break', requireLocationSession, dailyBreak);

=======
function buildTrackPoints(trackRows, attRow) {
  const points = [];
  if (attRow) {
    if (attRow.checkin_at && attRow.checkin_lat != null && attRow.checkin_lng != null) {
      points.push({
        latitude: Number(attRow.checkin_lat),
        longitude: Number(attRow.checkin_lng),
        accuracy: null,
        source: 'check_in',
        recorded_at: new Date(attRow.checkin_at).toISOString(),
        _ts: new Date(attRow.checkin_at).getTime(),
      });
    }
    if (attRow.checkout_at && attRow.checkout_lat != null && attRow.checkout_lng != null) {
      points.push({
        latitude: Number(attRow.checkout_lat),
        longitude: Number(attRow.checkout_lng),
        accuracy: null,
        source: 'check_out',
        recorded_at: new Date(attRow.checkout_at).toISOString(),
        _ts: new Date(attRow.checkout_at).getTime(),
      });
    }
  }
  for (const r of trackRows) {
    points.push({
      latitude: Number(r.latitude),
      longitude: Number(r.longitude),
      accuracy: r.accuracy != null ? Number(r.accuracy) : null,
      source: 'gps',
      recorded_at: new Date(r.recorded_at).toISOString(),
      _ts: new Date(r.recorded_at).getTime(),
    });
  }
  points.sort((a, b) => a._ts - b._ts);

  // Deduplikasi titik berurutan dengan koordinat identik dan sumber sama
  const deduped = [];
  for (const pt of points) {
    const prev = deduped[deduped.length - 1];
    if (
      prev &&
      Math.abs(prev.latitude - pt.latitude) < 1e-6 &&
      Math.abs(prev.longitude - pt.longitude) < 1e-6 &&
      prev.source === pt.source
    ) {
      continue;
    }
    deduped.push({
      latitude: pt.latitude,
      longitude: pt.longitude,
      accuracy: pt.accuracy,
      source: pt.source,
      recorded_at: pt.recorded_at,
    });
  }
  return deduped;
}

>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
router.get('/positions', requireLocationSession, async (req, res) => {
  const actor = req.locationActor;
  const isManager = isManagerRole(actor);
  if (!isManager && actor.role !== 'sales') {
    return res.status(403).json({ message: 'Akun tidak memiliki akses ke monitoring posisi.' });
  }

  try {
    await ensureAttendanceSchema();
    const targetDate =
      typeof req.query.date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(req.query.date)
        ? req.query.date
        : null;

    const [rows] = await pool.query(`
      SELECT a.id AS attendance_id, DATE_FORMAT(a.tanggal, '%Y-%m-%d') AS tanggal,
             TIME_FORMAT(a.checkin_at, '%H:%i') AS checkin_time,
             TIME_FORMAT(a.checkout_at, '%H:%i') AS checkout_time,
             a.checkin_photo IS NOT NULL AS has_checkin_evidence,
             a.checkout_photo IS NOT NULL AS has_checkout_evidence,
             u.id, u.name, u.kode_sales,
             br.used_seconds + TIMESTAMPDIFF(SECOND, br.started_at, NOW()) AS break_seconds,
             (SELECT r.jalur FROM sales_routes r
               WHERE r.sales_id = u.id AND r.tanggal = CURDATE()
                 AND r.status = 'dalam_perjalanan' AND r.jalur IS NOT NULL
                 AND loc.recorded_at >= r.updated_at
                 AND loc.recorded_at >= NOW() - INTERVAL 5 MINUTE
               ORDER BY r.updated_at DESC, r.id DESC LIMIT 1) AS active_path,
             loc.latitude AS gps_lat, loc.longitude AS gps_lng, loc.accuracy AS gps_accuracy,
             UNIX_TIMESTAMP(loc.recorded_at) AS gps_time,
             cin.checkin_lat AS in_lat, cin.checkin_lng AS in_lng,
             UNIX_TIMESTAMP(cin.checkin_at) AS in_time,
             cout.checkout_lat AS out_lat, cout.checkout_lng AS out_lng,
             UNIX_TIMESTAMP(cout.checkout_at) AS out_time
      FROM users u
      LEFT JOIN sales_breaks br ON br.sales_id = u.id AND br.active = 1
        AND DATE(br.started_at) = CURDATE()
        AND EXISTS (SELECT 1 FROM attendances att WHERE att.sales_id = u.id
          AND att.tanggal = CURDATE() AND att.checkin_at IS NOT NULL AND att.checkout_at IS NULL)
      LEFT JOIN location_tracks loc ON loc.id = (
        SELECT id FROM location_tracks
        WHERE sales_id = u.id ORDER BY recorded_at DESC, id DESC LIMIT 1
      )
      LEFT JOIN attendances cin ON cin.id = (
        SELECT id FROM attendances WHERE sales_id = u.id
          AND checkin_at IS NOT NULL AND checkin_lat IS NOT NULL AND checkin_lng IS NOT NULL
        ORDER BY checkin_at DESC, id DESC LIMIT 1
      )
      LEFT JOIN attendances cout ON cout.id = (
        SELECT id FROM attendances WHERE sales_id = u.id
          AND checkout_at IS NOT NULL AND checkout_lat IS NOT NULL AND checkout_lng IS NOT NULL
        ORDER BY checkout_at DESC, id DESC LIMIT 1
      )
      LEFT JOIN attendances a ON a.id = CASE
        WHEN loc.recorded_at >= GREATEST(COALESCE(cin.checkin_at, '1000-01-01'), COALESCE(cout.checkout_at, '1000-01-01'))
          THEN (SELECT id FROM attendances WHERE sales_id = u.id AND tanggal = DATE(loc.recorded_at) ORDER BY id DESC LIMIT 1)
        WHEN cout.checkout_at >= COALESCE(cin.checkin_at, '1000-01-01') THEN cout.id
        ELSE cin.id END
      WHERE u.role = 'sales' AND u.deleted_at IS NULL ${isManager ? '' : 'AND u.id = ?'}
      ORDER BY u.name, u.id
    `, isManager ? [] : [actor.id]);

    const salesIds = rows.map((r) => Number(r.id));
    const tracksBySales = {};
    const attBySales = {};

    if (salesIds.length > 0) {
      const dateExpr = targetDate ? '?' : 'CURDATE()';
      const trackParams = targetDate ? [salesIds, targetDate] : [salesIds];
      const [trackRows] = await pool.query(
        `SELECT sales_id, latitude, longitude, accuracy, recorded_at
         FROM location_tracks
         WHERE sales_id IN (?) AND DATE(recorded_at) = ${dateExpr}
         ORDER BY recorded_at ASC, id ASC`,
        trackParams
      );
      for (const tr of trackRows) {
        const sid = Number(tr.sales_id);
        if (!tracksBySales[sid]) tracksBySales[sid] = [];
        tracksBySales[sid].push(tr);
      }

      const attParams = targetDate ? [salesIds, targetDate] : [salesIds];
      const [attRows] = await pool.query(
        `SELECT sales_id, checkin_at, checkin_lat, checkin_lng, checkout_at, checkout_lat, checkout_lng
         FROM attendances
         WHERE sales_id IN (?) AND tanggal = ${dateExpr}
         ORDER BY id DESC`,
        attParams
      );
      for (const ar of attRows) {
        const sid = Number(ar.sales_id);
        if (!attBySales[sid]) attBySales[sid] = ar;
      }
    }

    return res.json({ data: rows.map((row) => {
      const sid = Number(row.id);
      const candidates = [
        { source: 'gps', latitude: row.gps_lat, longitude: row.gps_lng, accuracy: row.gps_accuracy, time: row.gps_time },
        { source: 'check_out', latitude: row.out_lat, longitude: row.out_lng, time: row.out_time },
        { source: 'check_in', latitude: row.in_lat, longitude: row.in_lng, time: row.in_time },
      ].filter((position) => position.time != null);
      candidates.sort((a, b) => Number(b.time) - Number(a.time));
      const latest = candidates[0];
      const track = buildTrackPoints(tracksBySales[sid] || [], attBySales[sid] || null);
      return {
<<<<<<< HEAD
        id: Number(row.id),
        break_seconds: row.break_seconds == null ? null : Number(row.break_seconds),
        off_route: latest?.source === 'gps' && offRoute(row.active_path, Number(latest.latitude),
          Number(latest.longitude), latest.accuracy),
=======
        id: sid,
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
        name: row.name,
        kode_sales: row.kode_sales,
        latitude: latest ? Number(latest.latitude) : null,
        longitude: latest ? Number(latest.longitude) : null,
        accuracy: latest?.accuracy != null ? Number(latest.accuracy) : null,
        recorded_at: latest ? new Date(Number(latest.time) * 1000).toISOString() : null,
        source: latest?.source ?? null,
        track,
        attendance: row.attendance_id == null ? null : {
          id: Number(row.attendance_id),
          sales_id: sid,
          sales_name: row.name,
          tanggal: row.tanggal,
          checkin_time: row.checkin_time,
          checkout_time: row.checkout_time,
          has_checkin_evidence: Boolean(row.has_checkin_evidence),
          has_checkout_evidence: Boolean(row.has_checkout_evidence),
        },
      };
    }) });
  } catch (error) {
    console.error('[GET /api/monitoring/positions] Error:', error);
    return res.status(500).json({ message: 'Gagal memuat posisi sales.' });
  }
});

router.get('/positions/:salesId/track', requireLocationSession, async (req, res) => {
  const actor = req.locationActor;
  const isManager = isManagerRole(actor);
  const salesId = Number(req.params.salesId);
  if (!isManager && Number(actor.id) !== salesId) {
    return res.status(403).json({ message: 'Akses ditolak: Anda hanya dapat melihat jejak posisi sendiri.' });
  }
  const targetDate =
    typeof req.query.date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(req.query.date)
      ? req.query.date
      : null;

  try {
    await ensureAttendanceSchema();
    const dateExpr = targetDate ? '?' : 'CURDATE()';
    const params = targetDate ? [salesId, targetDate] : [salesId];
    const [trackRows] = await pool.query(
      `SELECT sales_id, latitude, longitude, accuracy, recorded_at
       FROM location_tracks
       WHERE sales_id = ? AND DATE(recorded_at) = ${dateExpr}
       ORDER BY recorded_at ASC, id ASC`,
      params
    );
    const [attRows] = await pool.query(
      `SELECT sales_id, checkin_at, checkin_lat, checkin_lng, checkout_at, checkout_lat, checkout_lng
       FROM attendances
       WHERE sales_id = ? AND tanggal = ${dateExpr}
       ORDER BY id DESC LIMIT 1`,
      params
    );
    const track = buildTrackPoints(trackRows, attRows[0] || null);
    return res.json({ status: true, count: track.length, data: track });
  } catch (error) {
    console.error('[GET /api/monitoring/positions/:salesId/track] Error:', error);
    return res.status(500).json({ message: 'Gagal memuat jejak perjalanan sales.' });
  }
});

router.post('/positions', requireLocationSession, async (req, res) => {
  if (req.locationActor.role !== 'sales') {
    return res.status(403).json({ message: 'Hanya akun sales yang dapat mengirim posisi.' });
  }
  const { latitude, longitude, accuracy } = req.body ?? {};
  if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90 ||
      !Number.isFinite(longitude) || longitude < -180 || longitude > 180 ||
      (accuracy != null && (!Number.isFinite(accuracy) || accuracy < 0 || accuracy > 99_999_999.99))) {
    return res.status(400).json({ message: 'Koordinat atau akurasi lokasi tidak valid.' });
  }

  try {
    await pool.query(
      'INSERT INTO location_tracks (sales_id, latitude, longitude, accuracy, recorded_at) VALUES (?, ?, ?, ?, NOW())',
      [req.locationActor.id, latitude, longitude, accuracy ?? null]
    );
    return res.status(201).json({ message: 'Posisi tersimpan.' });
  } catch (error) {
    console.error('[POST /api/monitoring/positions] Error:', error);
    return res.status(500).json({ message: 'Gagal menyimpan posisi.' });
  }
});

// --------------------------------------------------------
// GET /api/monitoring/summary
// Mengagregasi data langsung dari modul sumber (users, attendances, sales_routes, transactions, activity_logs)
// --------------------------------------------------------
router.get('/summary', async (req, res) => {
  try {
    await ensureUsersSchema();
    await ensureAttendanceSchema();
    await ensureRouteSchema();
    await ensureTransactionSchema();

    const { start_date, end_date, sales_id } = req.query;
    const actor = await resolveActor(req);

    // Terapkan filter hak akses: Sales hanya dapat melihat datanya sendiri
    let targetSalesId = sales_id ? Number(sales_id) : null;
    if (actor && !isManagerRole(actor)) {
      targetSalesId = Number(actor.id);
    }

    // 1. Jumlah Sales aktif
    const [salesCountRows] = await pool.query(
      "SELECT COUNT(*) AS cnt FROM users WHERE role = 'sales' AND is_active = 1 AND deleted_at IS NULL"
    );
    const activeSalesCount = Number(salesCountRows[0]?.cnt || 0);

    // 2. Ringkasan kehadiran pada periode terpilih
    let attQuery = 'SELECT status, COUNT(*) AS cnt FROM attendances WHERE 1=1';
    const attParams = [];
    if (targetSalesId) {
      attQuery += ' AND sales_id = ?';
      attParams.push(targetSalesId);
    }
    if (start_date) {
      attQuery += ' AND tanggal >= ?';
      attParams.push(start_date);
    }
    if (end_date) {
      attQuery += ' AND tanggal <= ?';
      attParams.push(end_date);
    }
    attQuery += ' GROUP BY status';
    const [attRows] = await pool.query(attQuery, attParams);

    const attMap = { hadir: 0, terlambat: 0, izin: 0, sakit: 0, alfa: 0 };
    for (const r of attRows) {
      attMap[r.status] = Number(r.cnt || 0);
    }
    const attTotal = Object.values(attMap).reduce((a, b) => a + b, 0);

    // 3. Ringkasan jadwal & penyelesaian kunjungan
    let routeQuery = 'SELECT status, COUNT(*) AS cnt FROM sales_routes WHERE 1=1';
    const routeParams = [];
    if (targetSalesId) {
      routeQuery += ' AND sales_id = ?';
      routeParams.push(targetSalesId);
    }
    if (start_date) {
      routeQuery += ' AND tanggal >= ?';
      routeParams.push(start_date);
    }
    if (end_date) {
      routeQuery += ' AND tanggal <= ?';
      routeParams.push(end_date);
    }
    routeQuery += ' GROUP BY status';
    const [routeRows] = await pool.query(routeQuery, routeParams);

    let routePending = 0;
    let routeInProgress = 0;
    let routeCompleted = 0;
    let routeCancelled = 0;
    for (const r of routeRows) {
      const cnt = Number(r.cnt || 0);
      if (r.status === 'selesai') routeCompleted += cnt;
      else if (r.status === 'dalam_perjalanan') routeInProgress += cnt;
      else if (r.status === 'dibatalkan' || r.status === 'dilewati') routeCancelled += cnt;
      else routePending += cnt;
    }
    const routeTotal = routePending + routeInProgress + routeCompleted + routeCancelled;

    // 4. Ringkasan omzet & status verifikasi transaksi (hanya status_verifikasi = 'disetujui' masuk ke omzet)
    let txQuery = 'SELECT status_verifikasi, COUNT(*) AS cnt, COALESCE(SUM(total), 0) AS sum_total FROM transactions WHERE 1=1';
    const txParams = [];
    if (targetSalesId) {
      txQuery += ' AND sales_id = ?';
      txParams.push(targetSalesId);
    }
    if (start_date) {
      txQuery += ' AND tanggal >= ?';
      txParams.push(start_date);
    }
    if (end_date) {
      txQuery += ' AND tanggal <= ?';
      txParams.push(end_date);
    }
    txQuery += ' GROUP BY status_verifikasi';
    const [txRows] = await pool.query(txQuery, txParams);

    let approvedOmzet = 0;
    let approvedTxCount = 0;
    let pendingTxCount = 0;
    let rejectedTxCount = 0;
    for (const r of txRows) {
      const cnt = Number(r.cnt || 0);
      if (r.status_verifikasi === 'disetujui') {
        approvedTxCount = cnt;
        approvedOmzet = Number(r.sum_total || 0);
      } else if (r.status_verifikasi === 'ditolak') {
        rejectedTxCount = cnt;
      } else {
        pendingTxCount += cnt;
      }
    }

    // 5. Aktivitas terbaru dari activity_logs
    let logQuery = `
      SELECT al.id, al.user_id, u.name AS user_name, al.modul, al.aksi, al.deskripsi, al.created_at
      FROM activity_logs al
      LEFT JOIN users u ON al.user_id = u.id
      WHERE 1=1
    `;
    const logParams = [];
    if (targetSalesId) {
      logQuery += ' AND al.user_id = ?';
      logParams.push(targetSalesId);
    }
    logQuery += ' ORDER BY al.created_at DESC, al.id DESC LIMIT 15';
    const [logRows] = await pool.query(logQuery, logParams);

    return res.json({
      status: true,
      timezone: 'WIB (Asia/Jakarta, UTC+7)',
      filters: {
        start_date: start_date || null,
        end_date: end_date || null,
        sales_id: targetSalesId,
      },
      data: {
        active_sales_count: activeSalesCount,
        attendance: {
          hadir: attMap.hadir,
          terlambat: attMap.terlambat,
          izin: attMap.izin,
          sakit: attMap.sakit,
          alfa: attMap.alfa,
          total: attTotal,
        },
        routes: {
          total: routeTotal,
          selesai: routeCompleted,
          dalam_perjalanan: routeInProgress,
          belum_dikunjungi: routePending,
          dibatalkan: routeCancelled,
        },
        transactions: {
          approved_omzet: approvedOmzet,
          disetujui_count: approvedTxCount,
          menunggu_count: pendingTxCount,
          ditolak_count: rejectedTxCount,
          total_count: approvedTxCount + pendingTxCount + rejectedTxCount,
        },
        recent_activities: logRows.map((r) => ({
          id: Number(r.id),
          user_id: r.user_id ? Number(r.user_id) : null,
          user_name: r.user_name || 'Sistem',
          modul: r.modul,
          aksi: r.aksi,
          deskripsi: r.deskripsi || '',
          created_at: r.created_at ? new Date(r.created_at).toISOString() : null,
        })),
        formulas: {
          kehadiran: 'Jumlah hari hadir + terlambat dibanding total catatan absensi pada periode terpilih.',
          penyelesaian_kunjungan: 'Jumlah kunjungan berstatus Selesai dibanding total jadwal kunjungan pada periode terpilih.',
          omzet_tercatat: 'Total nilai transaksi penjualan yang berstatus Disetujui (bukan komisi atau laba).',
        },
      },
    });
  } catch (error) {
    console.error('[GET /api/monitoring/summary] Error:', error);
    return res.status(500).json({ message: 'Gagal memuat ringkasan monitoring: ' + error.message });
  }
});

module.exports = {
  router,
  ensureLocationTracksSchema,
};
