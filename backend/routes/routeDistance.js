function parsePath(value) {
  if (typeof value !== 'string' || value.length > 8000) return null;
  const lines = value.trim().split('\n');
  if (lines.length < 2 || lines.length > 100) return null;
  const points = [];
  for (const line of lines) {
    const parts = line.split(',');
    if (parts.length !== 2 || parts.some(p => !p.trim())) return null;
    const [lat, lng] = parts.map(Number);
    if (!(Math.abs(lat) <= 90 && Math.abs(lng) <= 180)) return null;
    points.push([lat, lng]);
  }
  return points;
}

// Local tangent plane in metres for short sales-route segments.
function offRoute(path, lat, lng, accuracy) {
  const points = parsePath(path);
  if (!points) return false;
  const scale = 111195 * Math.cos(lat * Math.PI / 180);
  let previous;
  for (const [y, x] of points) {
    const current = [(x - lng) * scale, (y - lat) * 111195];
    if (previous) {
      const [a, b] = previous;
      const dx = current[0] - a;
      const dy = current[1] - b;
      const t = Math.max(0, Math.min(1, -(a * dx + b * dy) / (dx * dx + dy * dy || 1)));
      if (Math.hypot(a + t * dx, b + t * dy) <= 500 + Number(accuracy || 0)) return false;
    }
    previous = current;
  }
  return true;
}

module.exports = { parsePath, offRoute };
