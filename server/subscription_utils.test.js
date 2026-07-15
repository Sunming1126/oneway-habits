const test = require('node:test');
const assert = require('node:assert/strict');
const { appleAppAccountTokenForUserId } = require('./subscription_utils');

test('creates a stable UUID app account token', () => {
  assert.equal(
    appleAppAccountTokenForUserId('u_123456'),
    '07e59fe0-f25c-50f9-9c45-367ff96571d6'
  );
});

test('does not expose the raw app user ID', () => {
  const token = appleAppAccountTokenForUserId('private-user-id');
  assert.match(token, /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  assert.equal(token.includes('private-user-id'), false);
});
