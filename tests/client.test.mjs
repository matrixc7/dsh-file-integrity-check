import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

function renderClientAfterScan(responsePayload) {
  let factoryFn = null;
  const state = [];
  let idx = 0;
  const React = {
    Component: class {},
    createElement(type, props, ...children) { return { type, props: props || {}, children }; },
    useState(init) { const i = idx++; if (!(i in state)) state[i] = typeof init === 'function' ? init() : init; return [state[i], (v) => { state[i] = typeof v === 'function' ? v(state[i]) : v; }]; },
    useMemo: (fn) => fn(),
    useCallback: (fn) => fn,
    useEffect() {},
  };
  let Page = null;
  const ctx = { window: { localStorage: { getItem: () => null, setItem() {}, removeItem() {} }, setInterval: () => 1, clearInterval() {}, __ModuleLoader__: { load(m) { factoryFn = m.factory; } } }, fetch: async () => ({ ok: true, json: async () => responsePayload }), Date, Set, Array, Object, String, Number, Boolean, Math, JSON, Error };
  vm.runInNewContext(readFileSync(new URL('../client.js', import.meta.url), 'utf8'), ctx);
  factoryFn(() => React).apply({ slots: { inject: (_s, fn) => fn(), register(m, c) { if (m.name === 'main') Page = c; } } });
  const render = () => { idx = 0; return Page({ useWorkspaces: () => ({ items: [{ workspaceId: 'w1', title: 'WS', path: 'C:\\ws' }] }) }); };
  const walk = (n) => !n || typeof n === 'boolean' ? '' : typeof n === 'string' || typeof n === 'number' ? String(n) : Array.isArray(n) ? n.map(walk).join(' ') : typeof n.type === 'function' ? (n.type.prototype instanceof React.Component ? walk(n.children) : walk(n.type(Object.assign({}, n.props, { children: n.children })))) : walk(n.children);
  const findBtn = (n, label) => !n || typeof n !== 'object' ? null : Array.isArray(n) ? n.map((x) => findBtn(x, label)).find(Boolean) : n.type === 'button' && String(n.children) === label ? n : findBtn(n.children, label) || (typeof n.type === 'function' ? findBtn(n.type.prototype instanceof React.Component ? n.children : n.type(Object.assign({}, n.props, { children: n.children })), label) : null);
  return { render, walk, findBtn };
}

test('shows unreadable directory warning instead of pass or done', async () => {
  const payload = { ok: false, result: { ok: false, roots: [{ path: 'C:\\ws', dirs: 2, low: 0, sid: 0, skipped: 0, elapsedMs: 5, hits: [], errors: [{ path: 'C:\\ws\\locked', message: 'dacl=5' }] }], totals: { dirs: 2, low: 0, sid: 0, errors: 1 } } };
  const { render, walk, findBtn } = renderClientAfterScan(payload);
  findBtn(render(), '扫描').props.onClick({ stopPropagation() {} });
  await new Promise((r) => setImmediate(r));
  const text = walk(render());
  assert.match(text, /无法读取/);
  assert.doesNotMatch(text, /未发现 Low 标签|✓ 完成|，通过/);
});
