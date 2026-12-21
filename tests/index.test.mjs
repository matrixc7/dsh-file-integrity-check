import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { test } from 'node:test';
import { createHandler } from '../index.js';

function makeReq(method, bodyText) {
  const req = new EventEmitter();
  req.method = method;
  req.destroy = () => {};
  queueMicrotask(() => {
    if (bodyText !== undefined) req.emit('data', Buffer.from(bodyText, 'utf8'));
    req.emit('end');
  });
  return req;
}

function makeRes() {
  const headers = {};
  let resolveDone;
  const done = new Promise((r) => {
    resolveDone = r;
  });
  const res = {
    statusCode: 0,
    setHeader(name, value) {
      headers[name.toLowerCase()] = value;
    },
    end(payload) {
      res.body = payload ? JSON.parse(payload) : null;
      resolveDone(res);
    },
    headers,
    done,
  };
  return res;
}

test('rejects requests on non-win32 platform with 400', async () => {
  const handle = createHandler({ platform: 'linux' });
  const res = makeRes();
  await handle(makeReq('GET'), res);
  assert.equal(res.statusCode, 400);
  assert.equal(res.body.ok, false);
});

test('rejects non-object json body with 400', async () => {
  const handle = createHandler({ platform: 'win32' });
  const res = makeRes();
  await handle(makeReq('POST', '"not-an-object"'), res);
  assert.equal(res.statusCode, 400);
  assert.equal(res.body.ok, false);
});

test('rejects concurrent write actions with 409 and releases lock after completion', async () => {
  let releaseFirst;
  const firstPending = new Promise((r) => {
    releaseFirst = r;
  });
  let callCount = 0;
  const handle = createHandler({
    platform: 'win32',
    existsSync: () => true,
    runPowerShell: async () => {
      callCount++;
      if (callCount === 1) await firstPending;
      return { ok: true, timedOut: false, timeoutMs: 300000, code: 0, stdout: '{"ok":true}', stderr: '', message: null };
    },
  });

  const res1 = makeRes();
  const p1 = handle(makeReq('POST', JSON.stringify({ action: 'fix', path: '/workspace-a' })), res1);
  await new Promise((r) => setImmediate(r));

  const res2 = makeRes();
  await handle(makeReq('POST', JSON.stringify({ action: 'rollback', path: '/workspace-a' })), res2);
  assert.equal(res2.statusCode, 409);
  assert.equal(res2.body.ok, false);

  releaseFirst();
  await p1;
  assert.equal(res1.statusCode, 200);
  assert.equal(res1.body.ok, true);

  const res3 = makeRes();
  await handle(makeReq('POST', JSON.stringify({ action: 'delete-record', path: '/workspace-a' })), res3);
  assert.equal(res3.statusCode, 200);
  assert.equal(res3.body.ok, true);
});

test('reports clear error when powershell subprocess times out', async () => {
  const handle = createHandler({
    platform: 'win32',
    existsSync: () => true,
    runPowerShell: async (_args, timeoutMs) => ({
      ok: false,
      timedOut: true,
      timeoutMs,
      code: 0,
      stdout: '',
      stderr: '',
      message: 'Command failed',
    }),
  });
  const res = makeRes();
  await handle(makeReq('POST', JSON.stringify({ action: 'records' })), res);
  assert.equal(res.statusCode, 500);
  assert.equal(res.body.ok, false);
  assert.match(res.body.error, /超时/);
});
