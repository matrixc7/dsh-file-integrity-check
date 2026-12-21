import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

function mountClient(fetchHandler, items = [{ workspaceId: 'w1', title: 'WS', path: 'C:\\ws' }]) {
  let factoryFn = null;
  const state = [];
  const effects = [];
  let idx = 0;
  const React = {
    Component: class {},
    createElement(type, props, ...children) { return { type, props: props || {}, children }; },
    useState(init) { const i = idx++; if (!(i in state)) state[i] = typeof init === 'function' ? init() : init; return [state[i], (v) => { state[i] = typeof v === 'function' ? v(state[i]) : v; }]; },
    useMemo: (fn) => fn(),
    useCallback: (fn) => fn,
    useEffect(fn) { effects.push(fn); },
  };
  let Page = null;
  const ctx = { window: { localStorage: { getItem: () => null, setItem() {}, removeItem() {} }, setInterval: () => 1, clearInterval() {}, __ModuleLoader__: { load(m) { factoryFn = m.factory; } } }, fetch: fetchHandler, Date, Set, Array, Object, String, Number, Boolean, Math, JSON, Error };
  vm.runInNewContext(readFileSync(new URL('../client.js', import.meta.url), 'utf8'), ctx);
  factoryFn(() => React).apply({ slots: { inject: (_s, fn) => fn(), register(m, c) { if (m.name === 'main') Page = c; } } });
  const render = () => { idx = 0; return Page({ useWorkspaces: () => ({ items }) }); };
  const walk = (n) => !n || typeof n === 'boolean' ? '' : typeof n === 'string' || typeof n === 'number' ? String(n) : Array.isArray(n) ? n.map(walk).join(' ') : typeof n.type === 'function' ? (n.type.prototype instanceof React.Component ? walk(n.children) : walk(n.type(Object.assign({}, n.props, { children: n.children })))) : walk(n.children);
  const findBtn = (n, label) => !n || typeof n !== 'object' ? null : Array.isArray(n) ? n.map((x) => findBtn(x, label)).find(Boolean) : n.type === 'button' && String(n.children) === label ? n : findBtn(n.children, label) || (typeof n.type === 'function' ? findBtn(n.type.prototype instanceof React.Component ? n.children : n.type(Object.assign({}, n.props, { children: n.children })), label) : null);
  return { render, walk, findBtn, flushEffects: () => { while (effects.length) effects.shift()(); } };
}

test('shows unreadable directory warning instead of pass or done', async () => {
  const payload = { ok: false, result: { ok: false, roots: [{ path: 'C:\\ws', dirs: 2, low: 0, sid: 0, skipped: 0, elapsedMs: 5, hits: [], errors: [{ path: 'C:\\ws\\locked', message: 'dacl=5' }] }], totals: { dirs: 2, low: 0, sid: 0, errors: 1 } } };
  const { render, walk, findBtn } = mountClient(async () => ({ ok: true, json: async () => payload }));
  findBtn(render(), '扫描').props.onClick({ stopPropagation() {} });
  await new Promise((r) => setImmediate(r));
  const text = walk(render());
  assert.match(text, /无法读取/);
  assert.doesNotMatch(text, /未发现 Low 标签|✓ 完成|，通过/);
});

test('clears previous workspace error after scan all succeeds', async () => {
  let step = 0;
  const items = [{ workspaceId: 'w1', title: 'A', path: 'C:\\a' }, { workspaceId: 'w2', title: 'B', path: 'C:\\b' }];
  const { render, walk, findBtn } = mountClient(async () => {
    step++;
    if (step === 1) return { ok: false, json: async () => ({ ok: false, error: '单工作区失败' }) };
    return { ok: true, json: async () => ({ ok: true, result: { ok: true, roots: [{ path: 'C:\\a', dirs: 1, low: 0, sid: 0, skipped: 0, elapsedMs: 1, hits: [], errors: [] }, { path: 'C:\\b', dirs: 1, low: 0, sid: 0, skipped: 0, elapsedMs: 1, hits: [], errors: [] }], totals: { dirs: 2, low: 0, sid: 0, errors: 0 } } }) };
  }, items);
  findBtn(render(), '扫描').props.onClick({ stopPropagation() {} });
  await new Promise((r) => setImmediate(r));
  assert.match(walk(render()), /单工作区失败/);
  findBtn(render(), '扫描全部工作区').props.onClick({ stopPropagation() {} });
  await new Promise((r) => setImmediate(r));
  assert.doesNotMatch(walk(render()), /单工作区失败/);
});

test('shows rollback failure details from result failed entries', async () => {
  const { render, walk, findBtn, flushEffects } = mountClient(async (_url, opts) => {
    const body = JSON.parse(opts.body);
    if (body.action === 'records') return { ok: true, json: async () => ({ ok: true, result: { records: [{ root: 'C:\\ws', dir: 'C:\\rb\\1', createdAt: '2026-12-21T08:00:00Z' }] } }) };
    return { ok: true, json: async () => ({ ok: false, result: { ok: false, restored: 0, failed: [{ path: 'C:\\ws', message: 'label: access denied' }] } }) };
  });
  walk(render());
  flushEffects();
  await new Promise((r) => setImmediate(r));
  findBtn(render(), '回滚到上次状态').props.onClick();
  await new Promise((r) => setImmediate(r));
  assert.match(walk(render()), /label: access denied/);
});
