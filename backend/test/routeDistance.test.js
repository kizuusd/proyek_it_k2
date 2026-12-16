const { test } = require('node:test');
const assert = require('node:assert/strict');
const { parsePath, offRoute } = require('../routes/routeDistance');

const path = '-6,106\n-6,106.1\n-6.1,106.1';

test('rejects missing or invalid path coordinates', () => {
  for (const input of [null, '1,2', '1,2\n91,3', '1,\n2,3', '1,2\n3,181']) {
    assert.equal(parsePath(input), null);
    assert.equal(offRoute(input, -6, 106, 0), false);
  }
});

test('measures closest segment and includes GPS uncertainty and endpoints', () => {
  assert.equal(offRoute(path, -6, 106.05, 0), false);
  assert.equal(offRoute(path, -6.05, 106.1, 0), false);
  assert.equal(offRoute(path, -6.005, 106.05, 0), true);
  assert.equal(offRoute(path, -6.005, 106.05, 60), false);
  assert.equal(offRoute(path, -6, 105.98, 0), true);
  assert.equal(offRoute('-6,106\n-6,106', -6, 106, 0), false);
});
