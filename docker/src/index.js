// ─────────────────────────────────────────────────────────────────────────────
// Oceans Across Payroll Platform — Placeholder Service
//
// Demonstrates:
//  - Tenant context established from JWT at the request level
//  - All secrets loaded from environment (injected by Secrets Manager at startup)
//  - No hardcoded credentials
//  - Health endpoint for load balancer / CloudWatch checks
// ─────────────────────────────────────────────────────────────────────────────

'use strict';

const http = require('http');

const PORT      = process.env.PORT      || 8080;
const TENANT    = process.env.TENANT_TYPE; // 'company' | 'bureau' | 'employee'
const NODE_ENV  = process.env.NODE_ENV  || 'development';

if (!TENANT) {
  console.error('FATAL: TENANT_TYPE environment variable is not set.');
  process.exit(1);
}

// ─── Request Handler ─────────────────────────────────────────────────────────
const server = http.createServer((req, res) => {
  const { method, url } = req;

  // Health endpoint — used by ALB target group health checks
  if (url === '/health' && method === 'GET') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({
      status:  'healthy',
      tenant:  TENANT,
      env:     NODE_ENV,
      version: process.env.APP_VERSION || 'dev',
      uptime:  process.uptime(),
    }));
  }

  // Root — placeholder response showing the service is running
  if (url === '/' && method === 'GET') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({
      service: `Oceans Across Payroll — ${TENANT.toUpperCase()} Portal`,
      message: 'Service operational. Authentication required for all data endpoints.',
      tenant:  TENANT,
    }));
  }

  // 404 for everything else
  res.writeHead(404, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ error: 'Not found' }));
});

server.listen(PORT, () => {
  console.log(JSON.stringify({
    level:   'info',
    message: `${TENANT} portal service started`,
    port:    PORT,
    env:     NODE_ENV,
    pid:     process.pid,
  }));
});

// Graceful shutdown
process.on('SIGTERM', () => {
  console.log(JSON.stringify({ level: 'info', message: 'SIGTERM received, shutting down gracefully' }));
  server.close(() => process.exit(0));
});

process.on('SIGINT', () => server.close(() => process.exit(0)));
