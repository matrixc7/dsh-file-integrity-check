window.__ModuleLoader__.load({
  id: '@local/dsh-file-integrity-check',
  factory(require) {
    const React = require('react');
    const h = React.createElement;
    const { useCallback, useEffect, useMemo, useState } = React;

    const PANEL_ID = 'workspace-integrity';
    const API = '/api/dsh-file-integrity-check/v2';
    const STORAGE_KEY = 'dsh.file-integrity-check.selected';

    const THEME_CSS = [
      '.dsh-fic-page {',
      '  --fic-card-fb: #f7f8fa;',
      '  --fic-surface-fb: #ffffff;',
      '  --fic-border-fb: #dfe3e8;',
      '  --fic-text-fb: #1f2328;',
      '  --fic-muted-fb: #5b636d;',
      '  --fic-brand-fb: #2563eb;',
      '  --fic-danger-fb: #cf222e;',
      '  --fic-warning-fb: #9a6700;',
      '  --fic-success-fb: #1a7f37;',
      '  --fic-card: var(--dsw-alias-bg-layer-2, var(--dsw-alias-bg-layer-1, var(--fic-card-fb)));',
      '  --fic-surface: var(--dsw-alias-bg-layer-1, var(--dsw-alias-bg-base, var(--fic-surface-fb)));',
      '  --fic-card-selected: color-mix(in srgb, var(--fic-brand) 11%, var(--fic-card));',
      '  --fic-border: var(--dsw-alias-border-l2, var(--dsw-alias-border-l1, var(--fic-border-fb)));',
      '  --fic-text: var(--dsw-alias-label-primary, var(--fic-text-fb));',
      '  --fic-muted: var(--dsw-alias-label-secondary, var(--dsw-alias-label-tertiary, var(--fic-muted-fb)));',
      '  --fic-brand: var(--dsw-alias-state-business-primary, var(--dsw-alias-brand-primary, var(--fic-brand-fb)));',
      '  --fic-on-brand: var(--dsw-alias-state-business-on-primary, #ffffff);',
      '  --fic-danger: var(--dsw-alias-state-error-primary, var(--dsw-alias-state-danger-primary, var(--fic-danger-fb)));',
      '  --fic-warning: var(--dsw-alias-state-warn-primary, var(--dsw-alias-state-warning-primary, var(--fic-warning-fb)));',
      '  --fic-success: var(--dsw-alias-state-success-primary, var(--fic-success-fb));',
      '}',
      'body[data-ds-dark-theme] .dsh-fic-page,',
      'html[data-theme="dark"] .dsh-fic-page,',
      'body[data-theme="dark"] .dsh-fic-page,',
      'html.dark .dsh-fic-page,',
      'body.dark .dsh-fic-page {',
      '  --fic-card-fb: #1b1f26;',
      '  --fic-surface-fb: #14171d;',
      '  --fic-border-fb: #30363d;',
      '  --fic-text-fb: #e6edf3;',
      '  --fic-muted-fb: #9ca3af;',
      '  --fic-brand-fb: #4f8cff;',
      '  --fic-danger-fb: #f87171;',
      '  --fic-warning-fb: #f59e0b;',
      '  --fic-success-fb: #34d399;',
      '}',
      '.dsh-fic-btn {',
      '  background: transparent;',
      '  transition: background-color 0.15s ease, border-color 0.15s ease, opacity 0.15s ease;',
      '}',
      '.dsh-fic-btn:hover:not(:disabled) {',
      '  background: var(--dsw-alias-interactive-bg-hover, color-mix(in srgb, currentColor 8%, transparent));',
      '}',
      '.dsh-fic-btn-primary {',
      '  background: var(--fic-brand);',
      '}',
      '.dsh-fic-btn-primary:hover:not(:disabled) {',
      '  background: var(--dsw-alias-button-primary-hover, color-mix(in srgb, var(--fic-brand) 88%, #000000));',
      '}',
      '.dsh-fic-card {',
      '  background: var(--fic-card);',
      '  transition: background-color 0.15s ease, border-color 0.15s ease;',
      '}',
      '.dsh-fic-card:hover:not(.is-selected) {',
      '  border-color: var(--dsw-alias-border-l1, var(--fic-border));',
      '  background: var(--dsw-alias-interactive-bg-hover, var(--fic-card));',
      '}',
    ].join('\n');

    const COLORS = {
      page: 'transparent',
      card: 'var(--fic-card)',
      surface: 'var(--fic-surface)',
      cardHover: 'var(--fic-card-selected)',
      border: 'var(--fic-border)',
      text: 'var(--fic-text)',
      muted: 'var(--fic-muted)',
      brand: 'var(--fic-brand)',
      onBrand: 'var(--fic-on-brand)',
      danger: 'var(--fic-danger)',
      warning: 'var(--fic-warning)',
      success: 'var(--fic-success)',
    };

    function PanelIcon({ size = 18, active }) {
      return h(
        'svg',
        {
          width: size,
          height: size,
          viewBox: '0 0 24 24',
          fill: 'none',
          stroke: 'currentColor',
          strokeWidth: active ? 2.1 : 1.8,
          strokeLinecap: 'round',
          strokeLinejoin: 'round',
          'aria-hidden': 'true',
        },
        h('path', { d: 'M12 3l7 3v5.5c0 4.4-2.9 7.6-7 9.5-4.1-1.9-7-5.1-7-9.5V6l7-3z' }),
        h('path', { d: 'M9 12.2l2.1 2.1 4-4.3' }),
      );
    }

    function badge(text, color) {
      return h(
        'span',
        {
          style: {
            display: 'inline-flex',
            alignItems: 'center',
            padding: '1px 7px',
            borderRadius: 999,
            fontSize: 11,
            lineHeight: '18px',
            color,
            background: 'color-mix(in srgb, currentColor 14%, transparent)',
            border: '1px solid color-mix(in srgb, currentColor 28%, transparent)',
            whiteSpace: 'nowrap',
          },
        },
        text,
      );
    }

    function button(label, onClick, options) {
      const opts = options || {};
      return h(
        'button',
        {
          type: 'button',
          className: opts.primary ? 'dsh-fic-btn dsh-fic-btn-primary' : 'dsh-fic-btn',
          onClick,
          disabled: Boolean(opts.disabled),
          style: {
            padding: '5px 11px',
            borderRadius: 6,
            border: '1px solid ' + (opts.primary ? COLORS.brand : COLORS.border),
            color: opts.primary ? COLORS.onBrand : COLORS.text,
            cursor: opts.disabled ? 'not-allowed' : 'pointer',
            opacity: opts.disabled ? 0.45 : 1,
            fontSize: 12,
            whiteSpace: 'nowrap',
          },
        },
        label,
      );
    }

    function ms(value) {
      if (!Number.isFinite(value)) return '—';
      return value < 1000 ? value + ' ms' : (value / 1000).toFixed(1) + ' s';
    }

    function time(value) {
      try {
        return new Date(value).toLocaleTimeString('zh-CN', { hour12: false });
      } catch (error) {
        return '';
      }
    }

    function hitLabel(hit) {
      const labels = [];
      if (hit.low) labels.push('Low');
      if (hit.sandboxSid) labels.push('S-1-4');
      if (hit.everyoneDeny) labels.push('Everyone-DENY');
      return labels.length ? labels.join(' + ') : '命中';
    }

    function Summary({ root }) {
      const cells = [
        ['目录数', root.dirs],
        ['Low 标签', root.low],
        ['S-1-4 授权', root.sid],
        ['跳过', root.skipped],
        ['用时', ms(root.elapsedMs)],
      ];
      return h(
        'div',
        {
          style: {
            display: 'grid',
            gridTemplateColumns: 'repeat(5, minmax(0, 1fr))',
            gap: 8,
            margin: '10px 0 12px',
          },
        },
        cells.map(([label, value]) =>
          h(
            'div',
            {
              key: label,
              style: {
                padding: '8px 10px',
                borderRadius: 8,
                background: COLORS.surface,
                border: '1px solid ' + COLORS.border,
              },
            },
            h('div', { style: { fontSize: 11, color: COLORS.muted } }, label),
            h(
              'div',
              {
                style: {
                  marginTop: 2,
                  fontSize: 17,
                  fontWeight: 600,
                  color:
                    label === 'Low 标签' && value > 0
                      ? COLORS.warning
                      : label === 'S-1-4 授权' && value > 0
                        ? COLORS.danger
                        : COLORS.text,
                },
              },
              value,
            ),
          ),
        ),
      );
    }

    function WorkspaceCard({ item, selected, result, hasRecord, busy, onSelect, onScan, onFix, onVerify }) {
      const root = result && result.root;
      const disabled = Boolean(busy);
      return h(
        'div',
        {
          className: selected ? 'dsh-fic-card is-selected' : 'dsh-fic-card',
          onClick: onSelect,
          style: {
            padding: '10px 12px',
            borderRadius: 9,
            border: '1px solid ' + (selected ? COLORS.brand : COLORS.border),
            background: selected ? COLORS.cardHover : undefined,
            cursor: 'pointer',
            display: 'flex',
            flexDirection: 'column',
            gap: 6,
          },
        },
        h(
          'div',
          { style: { display: 'flex', gap: 8, alignItems: 'baseline', justifyContent: 'space-between' } },
          h(
            'div',
            { style: { minWidth: 0 } },
            h('div', { style: { fontSize: 13, fontWeight: 600, color: COLORS.text } }, item.title || '未命名工作区'),
            h(
              'div',
              {
                title: item.path,
                style: {
                  marginTop: 2,
                  fontSize: 11,
                  color: COLORS.muted,
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                  direction: 'rtl',
                  textAlign: 'left',
                },
              },
              item.path,
            ),
          ),
          result || hasRecord
            ? h(
                'div',
                { style: { display: 'flex', gap: 4, flexWrap: 'wrap', justifyContent: 'flex-end' } },
                result
                  ? [
                      badge('Low ' + root.low, root.low > 0 ? COLORS.warning : COLORS.success),
                      badge('S-1-4 ' + root.sid, root.sid > 0 ? COLORS.danger : COLORS.success),
                    ]
                  : null,
                hasRecord ? badge('可回滚', COLORS.brand) : null,
              )
            : null,
        ),
        h(
          'div',
          { style: { display: 'flex', gap: 6, marginTop: 2 } },
          button('扫描', (event) => {
            event.stopPropagation();
            onScan();
          }, { disabled }),
          button('修复', (event) => {
            event.stopPropagation();
            onFix();
          }, { disabled, primary: Boolean(root && (root.low > 0 || root.sid > 0)) }),
          button('校验', (event) => {
            event.stopPropagation();
            onVerify();
          }, { disabled }),
        ),
      );
    }

    function Detail({ item, result, fix, record, error, pendingFix, pendingDelete, busy, onFixConfirm, onFixCancel, onRollback, onDeleteAsk, onDeleteRecord, onDeleteCancel }) {
      if (!item) {
        return h(
          'div',
          { style: { padding: 24, color: COLORS.muted, fontSize: 13, textAlign: 'center' } },
          '选择左侧的一个工作区，然后扫描。',
        );
      }
      const root = result && result.root;
      const hits = (root && root.hits) || [];
      const changes = fix && fix.backup && fix.backup.changes;
      const verify = fix && fix.verify;
      return h(
        'div',
        { style: { display: 'flex', flexDirection: 'column', gap: 10 } },
        h(
          'div',
          { style: { display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 12 } },
          h(
            'div',
            { style: { minWidth: 0 } },
            h('div', { style: { fontSize: 15, fontWeight: 650, color: COLORS.text } }, item.title || '未命名工作区'),
            h('div', { style: { marginTop: 2, fontSize: 11, color: COLORS.muted, wordBreak: 'break-all' } }, item.path),
          ),
          result ? h('div', { style: { fontSize: 11, color: COLORS.muted, whiteSpace: 'nowrap' } }, time(result.at)) : null,
        ),

        pendingFix
          ? h(
              'div',
              {
                style: {
                  padding: '9px 11px',
                  borderRadius: 8,
                  border: '1px solid ' + COLORS.warning,
                  background: 'color-mix(in srgb, ' + COLORS.warning + ' 12%, transparent)',
                  fontSize: 12,
                  color: COLORS.text,
                  display: 'flex',
                  gap: 10,
                  alignItems: 'center',
                  flexWrap: 'wrap',
                },
              },
              h('span', null, '将修改该工作区的 ACL，并在修改前自动备份。确定继续？'),
              button('确认修复', onFixConfirm, { primary: true, disabled: Boolean(busy) }),
              button('取消', onFixCancel, { disabled: Boolean(busy) }),
            )
          : null,

        error
          ? h(
              'div',
              {
                style: {
                  padding: '8px 11px',
                  borderRadius: 8,
                  border: '1px solid ' + COLORS.danger,
                  color: COLORS.danger,
                  fontSize: 12,
                  whiteSpace: 'pre-wrap',
                  wordBreak: 'break-all',
                },
              },
              error,
            )
          : null,

        root ? h(Summary, { root }) : null,

        hits.length > 0
          ? h(
              'div',
              null,
              h('div', { style: { fontSize: 12, fontWeight: 600, color: COLORS.text, marginBottom: 6 } }, '命中目录（' + hits.length + '）'),
              h(
                'div',
                {
                  style: {
                    maxHeight: 260,
                    overflow: 'auto',
                    border: '1px solid ' + COLORS.border,
                    borderRadius: 8,
                    background: COLORS.surface,
                  },
                },
                hits.map((hit, index) =>
                  h(
                    'div',
                    {
                      key: hit.path + index,
                      style: {
                        display: 'flex',
                        gap: 8,
                        alignItems: 'center',
                        padding: '6px 9px',
                        borderTop: index === 0 ? 'none' : '1px solid ' + COLORS.border,
                        fontSize: 11,
                      },
                    },
                    badge(hitLabel(hit), hit.low ? COLORS.warning : COLORS.danger),
                    h(
                      'span',
                      {
                        title: hit.path,
                        style: {
                          color: COLORS.text,
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                          direction: 'rtl',
                          textAlign: 'left',
                          flex: 1,
                        },
                      },
                      hit.path,
                    ),
                  ),
                ),
              ),
            )
          : root
            ? h(
                'div',
                { style: { fontSize: 12, color: COLORS.success } },
                '未发现 Low 标签或 S-1-4 授权残留。',
              )
            : null,

        fix || record
          ? h(
              'div',
              {
                style: {
                  padding: 11,
                  borderRadius: 8,
                  border: '1px solid ' + COLORS.border,
                  background: COLORS.card,
                  fontSize: 12,
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 6,
                },
              },
              fix ? h('div', { style: { fontWeight: 600, color: COLORS.text } }, '修复结果') : null,
              changes
                ? h(
                    'div',
                    { style: { color: COLORS.muted } },
                    '清除 S-1-4 / Everyone-DENY ACE：' + changes.removedAces + ' 条；恢复 Medium 标签：' + changes.labelsFixed + ' 个；失败：' + (changes.failed ? changes.failed.length : 0) + ' 项',
                  )
                : null,
              verify
                ? h(
                    'div',
                    { style: { color: verify.low === 0 && verify.sid === 0 ? COLORS.success : COLORS.danger } },
                    '复扫校验：Low=' + verify.low + '，S-1-4=' + verify.sid + (verify.low === 0 && verify.sid === 0 ? '，通过' : '，未通过'),
                  )
                : null,
              record
                ? h(
                    'div',
                    {
                      style: {
                        marginTop: 2,
                        padding: 10,
                        borderRadius: 8,
                        border: '1px solid ' + COLORS.border,
                        background: COLORS.surface,
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 6,
                      },
                    },
                    h('div', { style: { fontWeight: 600, color: COLORS.text } }, '上次可回滚状态'),
                    h(
                      'div',
                      { style: { color: COLORS.muted, fontSize: 11 } },
                      '记录时间：' + time(record.createdAt) + '　位置：' + record.dir,
                    ),
                    pendingDelete
                      ? h(
                          'div',
                          {
                            style: {
                              padding: '8px 10px',
                              borderRadius: 7,
                              border: '1px solid ' + COLORS.danger,
                              background: 'color-mix(in srgb, ' + COLORS.danger + ' 10%, transparent)',
                              fontSize: 12,
                              color: COLORS.text,
                              display: 'flex',
                              gap: 8,
                              alignItems: 'center',
                              flexWrap: 'wrap',
                            },
                          },
                          h('span', null, '永久删除这个回滚记录？删除后无法恢复。'),
                          button('确认删除', onDeleteRecord, { primary: true, disabled: Boolean(busy) }),
                          button('取消', onDeleteCancel, { disabled: Boolean(busy) }),
                        )
                      : h(
                          'div',
                          { style: { display: 'flex', gap: 6, marginTop: 2 } },
                          button('回滚到上次状态', onRollback, { primary: true, disabled: Boolean(busy) }),
                          button('删除记录', onDeleteAsk, { disabled: Boolean(busy) }),
                        ),
                  )
                : null,
            )
          : null,
      );
    }

    class ErrorBoundary extends React.Component {
      constructor(props) {
        super(props);
        this.state = { error: null };
      }
      static getDerivedStateFromError(error) {
        return { error };
      }
      render() {
        if (this.state.error) {
          return h(
            'div',
            { style: { padding: 24, color: 'var(--dsw-alias-state-error-primary, #e5534b)', fontSize: 13, whiteSpace: 'pre-wrap' } },
            '页面渲染错误：' + String(this.state.error && (this.state.error.stack || this.state.error)),
          );
        }
        return this.props.children;
      }
    }

    function SafePage(props) {
      return h(ErrorBoundary, null, h(WorkspaceAclPage, props));
    }

    function WorkspaceAclPage(props) {
      const { useWorkspaces } = props;
      const snapshot = useWorkspaces((state) => state);
      const items = useMemo(
        () =>
          (snapshot && Array.isArray(snapshot.items) ? snapshot.items : []).slice().sort((a, b) =>
            String(a.title || a.path).localeCompare(String(b.title || b.path), 'zh-CN'),
          ),
        [snapshot],
      );

      const [selectedId, setSelectedId] = useState(() => {
        try {
          return window.localStorage.getItem(STORAGE_KEY);
        } catch (error) {
          return null;
        }
      });
      const [results, setResults] = useState({});
      const [status, setStatus] = useState({ kind: 'idle', text: '', started: null });
      const [error, setError] = useState(null);
      const [busy, setBusy] = useState(null);
      const [pendingFix, setPendingFix] = useState(null);
      const [pendingDelete, setPendingDelete] = useState(null);
      const [fix, setFix] = useState(null);
      const [records, setRecords] = useState([]);
      const [now, setNow] = useState(Date.now());

      const selected = items.find((item) => item.workspaceId === selectedId) || null;
      const result = selected ? results[selected.path.toLowerCase()] : null;
      const selectedRecord = selected
        ? records.find((record) => String(record.root).toLowerCase() === String(selected.path).toLowerCase()) || null
        : null;

      useEffect(() => {
        if (items.length === 0) {
          setSelectedId(null);
          return;
        }
        if (!items.some((item) => item.workspaceId === selectedId)) {
          setSelectedId(items[0].workspaceId);
        }
      }, [items, selectedId]);

      useEffect(() => {
        const livePaths = new Set(items.map((item) => String(item.path || '').toLowerCase()));
        setResults((previous) => {
          const keys = Object.keys(previous);
          if (keys.every((key) => livePaths.has(key))) return previous;
          const next = {};
          for (const key of keys) {
            if (livePaths.has(key)) next[key] = previous[key];
          }
          return next;
        });
      }, [items]);

      useEffect(() => {
        try {
          if (selectedId) window.localStorage.setItem(STORAGE_KEY, selectedId);
          else window.localStorage.removeItem(STORAGE_KEY);
        } catch (error) {
          /* ignore */
        }
      }, [selectedId]);

      useEffect(() => {
        if (status.kind !== 'busy') return undefined;
        const id = window.setInterval(() => setNow(Date.now()), 1000);
        return () => window.clearInterval(id);
      }, [status.kind]);

      const merge = useCallback((roots, action, extra) => {
        setResults((previous) => {
          const next = Object.assign({}, previous);
          for (const root of roots || []) {
            if (!root || !root.path) continue;
            next[root.path.toLowerCase()] = { action, root, at: Date.now(), extra };
          }
          return next;
        });
      }, []);

      const loadRecords = useCallback(async () => {
        try {
          const response = await fetch(API, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ action: 'records' }),
          });
          const payload = await response.json();
          if (!response.ok || !payload.ok) return;
          setRecords(Array.isArray(payload.result && payload.result.records) ? payload.result.records : []);
        } catch (error) {
          /* records are optional; ignore transient failures */
        }
      }, []);

      useEffect(() => {
        loadRecords();
      }, [loadRecords]);

      const call = useCallback(
        async (action, paths) => {
          if (busy) return null;
          if (!paths || paths.length === 0) return null;
          setBusy({ action, paths });
          setError(null);
          setPendingFix(null);
          const started = Date.now();
          setStatus({ kind: 'busy', text: action === 'scan' ? '正在扫描' : action === 'verify' ? '正在校验' : '正在修复', started });
          try {
            const response = await fetch(API, {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ action, paths, apply: action === 'fix', deep: true }),
            });
            const payload = await response.json();
            if (!response.ok) {
              throw new Error(payload.error || payload.stderr || '请求失败');
            }
            const value = payload.result;
            if (!value) {
              throw new Error(payload.error || payload.stderr || '没有返回结果');
            }
            if (action === 'fix') {
              const roots = (value.verify && value.verify.roots) || value.roots || [];
              merge(roots, 'fix', value);
              setFix(value);
              await loadRecords();
            } else {
              merge(value.roots || [], action);
            }
            const rootCount = Array.isArray(value.roots) ? value.roots.length : 0;
            const dirCount = value.totals && Number.isFinite(value.totals.dirs) ? value.totals.dirs : null;
            const suffix = rootCount > 0 ? ` · ${rootCount} 个根目录${dirCount === null ? '' : ` / ${dirCount} 个目录`}` : '';
            setStatus({ kind: 'done', text: `完成${suffix}`, started: null });
            return value;
          } catch (caught) {
            setError(caught && caught.message ? caught.message : String(caught));
            setStatus({ kind: 'error', text: '失败', started: null });
            return null;
          } finally {
            setBusy(null);
          }
        },
        [busy, merge, loadRecords],
      );

      const rollback = useCallback(
        async (rootPath) => {
          if (busy || !rootPath) return;
          setBusy({ action: 'rollback', paths: [rootPath] });
          setError(null);
          setStatus({ kind: 'busy', text: '正在回滚', started: Date.now() });
          try {
            const response = await fetch(API, {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ action: 'rollback', path: rootPath }),
            });
            const payload = await response.json();
            if (!response.ok || !payload.ok) throw new Error(payload.error || payload.stderr || '回滚失败');
            await loadRecords();
            setStatus({ kind: 'done', text: '已回滚，请重新扫描确认', started: null });
            setFix(null);
          } catch (caught) {
            setError(caught && caught.message ? caught.message : String(caught));
            setStatus({ kind: 'error', text: '回滚失败', started: null });
          } finally {
            setBusy(null);
          }
        },
        [busy, loadRecords],
      );

      const removeRecord = useCallback(
        async (rootPath) => {
          if (busy || !rootPath) return;
          setBusy({ action: 'delete-record', paths: [rootPath] });
          setError(null);
          setStatus({ kind: 'busy', text: '正在删除回滚记录', started: Date.now() });
          try {
            const response = await fetch(API, {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ action: 'delete-record', path: rootPath }),
            });
            const payload = await response.json();
            if (!response.ok || !payload.ok || !payload.result || !payload.result.removed) {
              throw new Error(payload.error || payload.stderr || '删除回滚记录失败');
            }
            await loadRecords();
            setPendingDelete(null);
            setStatus({ kind: 'done', text: '回滚记录已永久删除', started: null });
          } catch (caught) {
            setError(caught && caught.message ? caught.message : String(caught));
            setStatus({ kind: 'error', text: '删除回滚记录失败', started: null });
          } finally {
            setBusy(null);
          }
        },
        [busy, loadRecords],
      );

      const elapsed = status.started ? Math.max(0, Math.floor((now - status.started) / 1000)) : 0;
      const allPaths = useMemo(() => items.map((item) => item.path), [items]);

      return h(
        'div',
        {
          className: 'dsh-fic-page',
          style: {
            height: '100%',
            overflow: 'auto',
            padding: '20px 22px 28px',
            color: COLORS.text,
            background: COLORS.page,
            boxSizing: 'border-box',
          },
        },
        h('style', null, THEME_CSS),
        h(
          'div',
          { style: { display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 16 } },
          h(
            'div',
            null,
            h('div', { style: { fontSize: 18, fontWeight: 700 } }, '文件完整性检查'),
            h(
              'div',
              { style: { marginTop: 4, fontSize: 12, color: COLORS.muted, lineHeight: 1.6 } },
              '只处理 Low 完整性标签、S-1-4-* 沙箱授权与 Everyone 的 DENY(DC)；正常授权（包括 X2 用户 (F)）不会改动。修复前自动备份。',
            ),
          ),
          button('扫描全部工作区', () => call('scan', allPaths), {
            primary: true,
            disabled: Boolean(busy) || allPaths.length === 0,
          }),
        ),

        status.kind !== 'idle'
          ? h(
              'div',
              {
                style: {
                  marginTop: 14,
                  padding: '8px 11px',
                  borderRadius: 8,
                  border: '1px solid ' + (status.kind === 'error' ? COLORS.danger : COLORS.border),
                  background: COLORS.card,
                  fontSize: 12,
                  color: status.kind === 'error' ? COLORS.danger : COLORS.muted,
                },
              },
              status.kind === 'busy' ? '⏳ ' : status.kind === 'done' ? '✓ ' : '✕ ',
              status.text,
              status.kind === 'busy' ? '，已用时 ' + elapsed + ' 秒' : '',
            )
          : null,

        h(
          'div',
          {
            style: {
              marginTop: 16,
              display: 'grid',
              gridTemplateColumns: 'minmax(260px, 340px) minmax(0, 1fr)',
              gap: 16,
              alignItems: 'start',
            },
          },
          h(
            'div',
            { style: { display: 'flex', flexDirection: 'column', gap: 8 } },
            items.length === 0
              ? h(
                  'div',
                  {
                    style: {
                      padding: 16,
                      borderRadius: 9,
                      border: '1px dashed ' + COLORS.border,
                      color: COLORS.muted,
                      fontSize: 12,
                      lineHeight: 1.7,
                    },
                  },
                  'DSH 里还没有工作区。先在侧边栏创建或打开一个工作区，这里会按工作区自动映射。',
                )
              : items.map((item) =>
                  h(WorkspaceCard, {
                    key: item.workspaceId,
                    item,
                    selected: item.workspaceId === selectedId,
                    result: results[item.path.toLowerCase()],
                    hasRecord: records.some(
                      (record) => String(record.root).toLowerCase() === String(item.path).toLowerCase(),
                    ),
                    busy,
                    onSelect: () => setSelectedId(item.workspaceId),
                    onScan: () => {
                      setSelectedId(item.workspaceId);
                      call('scan', [item.path]);
                    },
                    onFix: () => {
                      setSelectedId(item.workspaceId);
                      setPendingFix([item.path]);
                    },
                    onVerify: () => {
                      setSelectedId(item.workspaceId);
                      call('verify', [item.path]);
                    },
                  }),
                ),
          ),
          h(
            'div',
            {
              style: {
                minHeight: 240,
                padding: 14,
                borderRadius: 10,
                border: '1px solid ' + COLORS.border,
                background: COLORS.card,
              },
            },
            h(Detail, {
              item: selected,
              result,
              fix: result && result.action === 'fix' ? result.extra : null,
              record: selectedRecord,
              error,
              pendingFix,
              pendingDelete,
              busy,
              onFixConfirm: () => {
                const paths = pendingFix || [];
                setPendingFix(null);
                call('fix', paths);
              },
              onFixCancel: () => setPendingFix(null),
              onRollback: () => rollback(selected.path),
              onDeleteAsk: () => setPendingDelete(selected.path),
              onDeleteRecord: () => removeRecord(pendingDelete || selected.path),
              onDeleteCancel: () => setPendingDelete(null),
            }),
          ),
        ),
      );
    }

    return {
      inject: ['slots'],
      apply(ctx) {
        ctx.slots.inject('sidebar.panellist', () =>
          ctx.slots.register(
            {
              name: 'sidebar.panellist',
              id: PANEL_ID,
              order: 30,
              priority: -20,
              label: () => '文件完整性检查',
            },
            PanelIcon,
          ),
        );
        ctx.slots.inject('main', () =>
          ctx.slots.register(
            {
              name: 'main',
              key: PANEL_ID,
              priority: -20,
            },
            SafePage,
          ),
        );
      },
    };
  },
});
