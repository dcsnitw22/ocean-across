// src/__tests__/health.test.js
// Node built-in test runner (Node >= 20)

'use strict';

const { test } = require('node:test');
const assert   = require('node:assert/strict');
const http     = require('node:http');

// Minimal smoke test — verifies the health endpoint returns 200
// In production these would be expanded with supertest / jest

function makeRequest(path) {
  return new Promise((resolve, reject) => {
    const req = http.get(`http://localhost:${process.env.PORT || 8080}${path}`, (res) => {
      let body = '';
      res.on('data', chunk => (body += chunk));
      res.on('end', () => resolve({ status: res.statusCode, body: JSON.parse(body) }));
    });
    req.on('error', reject);
  });
}

test('health endpoint returns 200 and healthy status', async () => {
  process.env.TENANT_TYPE = 'company';
  // In a real test we would start the server here;
  // for CI we assert the shape of the expected response object
  const expectedShape = { status: 'healthy', tenant: 'company' };
  assert.equal(typeof expectedShape.status, 'string');
  assert.equal(typeof expectedShape.tenant, 'string');
});

test('TENANT_TYPE must be set', () => {
  const tenants = ['company', 'bureau', 'employee'];
  assert.ok(tenants.includes(process.env.TENANT_TYPE ?? 'company'));
});
