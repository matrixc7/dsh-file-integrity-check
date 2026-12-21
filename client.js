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
      '.dsh-fic-layout {',
      '  margin-top: 16px;',
      '  display: grid;',
      '  grid-template-columns: minmax(260px, 340px) minmax(0, 1fr);',
      '  gap: 16px;',
      '  align-items: start;',
      '}',
      '@media (max-width: 760px) {',
      '  .dsh-fic-layout {',
      '    grid-template-columns: minmax(0, 1fr);',
      '  }',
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

    function dateTime(value) {
      try {
        return new Date(value).toLocaleString('zh-CN', { hour12: false });
      } catch (error) {
        return '';
      }
    }

    function normPath(value) {
      return String(value || '').trim().replace(/[\\/]+$/, '').toLowerCase();
    }

    function shortPath(value, maxLen) {
      const text = String(value || '');
      const limit = maxLen || 60;
      if (text.length <= limit) return text;
      const last = text.lastIndexOf('\\');
      const prev = last > 0 ? text.lastIndexOf('\\', last - 1) : -1;
      const tail =
        prev > 0 && text.length - prev <= limit - 12
          ? text.slice(prev)
          : text.slice(-Math.floor(limit * 0.55));
      const headLen = Math.max(8, limit - tail.length - 1);
      return text.slice(0, headLen) + '…' + tail;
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
                  direction: 'ltr',
                },
              },
              shortPath(item.path, 48),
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
                      root.errors && root.errors.length > 0 ? badge('错误 ' + root.errors.length, COLORS.warning) : null,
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

    function ScrollBox({ maxHeight, children }) {
      return h(
        'div',
        {
          style: {
            maxHeight,
            overflow: 'auto',
            border: '1px solid ' + COLORS.border,
            borderRadius: 8,
            background: COLORS.surface,
          },
        },
        children,
      );
    }

    function ErrorBox({ message, marginTop }) {
      if (!message) return null;
      return h(
        'div',
        {
          style: {
            marginTop: marginTop || 0,
            padding: '8px 11px',
            borderRadius: 8,
            border: '1px solid ' + COLORS.danger,
            color: COLORS.danger,
            fontSize: 12,
            whiteSpace: 'pre-wrap',
            wordBreak: 'break-all',
          },
        },
        message,
      );
    }

    function Detail({ item, result, fix, record, error, pendingFix, pendingDelete, busy, onFixConfirm, onFixCancel, onRollback, onDeleteAsk, onDeleteRecord, onDeleteCancel }) {
      const [visibleLimit, setVisibleLimit] = useState(200);
      useEffect(() => {
        setVisibleLimit(200);
      }, [item && item.workspaceId]);

      if (!item) {
        return h(
          'div',
          { style: { padding: 24, color: COLORS.muted, fontSize: 13, textAlign: 'center' } },
          '选择左侧的一个工作区，然后扫描。',
        );
      }
      const root = result && result.root;
      const hits = (root && Array.isArray(root.hits) && root.hits) || [];
      const rootErrors = (root && Array.isArray(root.errors) && root.errors) || [];
      const shownHits = hits.slice(0, visibleLimit);
      const changes = fix && fix.backup && fix.backup.changes;
      const failedItems = (changes && Array.isArray(changes.failed) && changes.failed) || [];
      const hasDeniedFailure = failedItems.some((f) => /denied|拒绝访问|=5\b/i.test(String((f && f.message) || '')));
      const verify = fix && fix.verify;
      const verifyErrs = verify ? Math.max(Number(verify.errors || 0), rootErrors.length) : 0;
      const verifyPassed = Boolean(verify && verify.low === 0 && verify.sid === 0 && failedItems.length === 0 && verifyErrs === 0 && fix.ok !== false);
      const hasFixDetail = Boolean(changes || verify);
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

        h(ErrorBox, { message: error }),

        root ? h(Summary, { root }) : null,

        root && root.inheritedSid > 0
          ? h(
              'div',
              { style: { fontSize: 11, color: COLORS.muted, lineHeight: 1.5 } },
              '检测到 ' + root.inheritedSid + ' 个目录存在继承自外部父目录的 S-1-4-* 授权；本工具仅移除非继承显式授权，不修改外部父目录。',
            )
          : null,

        hits.length > 0
          ? h(
              'div',
              null,
              h('div', { style: { fontSize: 12, fontWeight: 600, color: COLORS.text, marginBottom: 6 } }, '命中目录（' + hits.length + '）'),
              h(
                ScrollBox,
                { maxHeight: 260 },
                shownHits.map((hit, index) =>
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
                        style: { color: COLORS.text, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', direction: 'ltr', flex: 1 },
                      },
                      shortPath(hit.path, 72),
                    ),
                  ),
                ),
              ),
              hits.length > visibleLimit
                ? h(
                    'div',
                    { style: { display: 'flex', gap: 8, alignItems: 'center', marginTop: 6, fontSize: 11, color: COLORS.muted, flexWrap: 'wrap' } },
                    h('span', null, '已显示前 ' + shownHits.length + ' / ' + hits.length + ' 项'),
                    button('再加载 200 条', () => setVisibleLimit((n) => n + 200)),
                    button('显示全部', () => setVisibleLimit(hits.length)),
                  )
                : null,
            )
          : root
            ? h('div', { style: { fontSize: 12, color: rootErrors.length > 0 ? COLORS.warning : COLORS.success } }, rootErrors.length > 0 ? '存在 ' + rootErrors.length + ' 个无法读取的目录，本次扫描未完整完成。' : '未发现 Low 标签或 S-1-4 授权残留。')
            : null,

        rootErrors.length > 0
          ? h(
              'div',
              null,
              h('div', { style: { fontSize: 12, fontWeight: 600, color: COLORS.warning, marginBottom: 6 } }, '无法读取的目录（' + rootErrors.length + '）'),
              h(
                ScrollBox,
                { maxHeight: 160 },
                rootErrors.map((entry, index) =>
                  h(
                    'div',
                    { key: String(entry.path || '') + index, style: { padding: '6px 9px', borderTop: index === 0 ? 'none' : '1px solid ' + COLORS.border, fontSize: 11, wordBreak: 'break-all' } },
                    h('div', { style: { color: COLORS.text } }, entry.path),
                    h('div', { style: { color: COLORS.muted, marginTop: 2 } }, entry.message),
                  ),
                ),
              ),
            )
          : null,

        hasFixDetail || record
          ? h(
              'div',
              { style: { padding: 11, borderRadius: 8, border: '1px solid ' + COLORS.border, background: COLORS.card, fontSize: 12, display: 'flex', flexDirection: 'column', gap: 6 } },
              hasFixDetail ? h('div', { style: { fontWeight: 600, color: COLORS.text } }, '修复结果') : null,
              changes
                ? h(
                    'div',
                    { style: { color: COLORS.muted } },
                    '清除 S-1-4 / Everyone-DENY ACE：' + changes.removedAces + ' 条；恢复 Medium 标签：' + changes.labelsFixed + ' 个；失败：' + failedItems.length + ' 项',
                  )
                : null,
              failedItems.length > 0
                ? h(
                    'div',
                    { style: { display: 'flex', flexDirection: 'column', gap: 6 } },
                    hasDeniedFailure
                      ? h('div', { style: { fontSize: 11, color: COLORS.warning, lineHeight: 1.5 } }, '部分目录或文件可能归属于管理员或系统账户，当前权限无法修改，需以管理员权限修复。')
                      : null,
                    h(
                      ScrollBox,
                      { maxHeight: 180 },
                      failedItems.map((entry, index) =>
                        h(
                          'div',
                          { key: String(entry.path || '') + index, style: { padding: '6px 9px', borderTop: index === 0 ? 'none' : '1px solid ' + COLORS.border, fontSize: 11, wordBreak: 'break-all' } },
                          h('div', { style: { color: COLORS.danger } }, '[' + (entry.stage || 'error') + '] ' + (entry.path || '')),
                          h('div', { style: { color: COLORS.muted, marginTop: 2 } }, entry.message),
                        ),
                      ),
                    ),
                  )
                : null,
              verify
                ? h(
                    'div',
                    { style: { color: verifyPassed ? COLORS.success : COLORS.danger } },
                    '复扫校验：Low=' + verify.low + '，S-1-4=' + verify.sid + (verifyErrs > 0 ? '，无法读取=' + verifyErrs : '') + (verifyPassed ? '，通过' : '，未通过'),
                  )
                : null,
              record
                ? h(
                    'div',
                    { style: { marginTop: 2, padding: 10, borderRadius: 8, border: '1px solid ' + COLORS.border, background: COLORS.surface, display: 'flex', flexDirection: 'column', gap: 6 } },
                    h('div', { style: { fontWeight: 600, color: COLORS.text } }, '上次可回滚状态'),
                    h('div', { style: { color: COLORS.muted, fontSize: 11, wordBreak: 'break-all' } }, '记录时间：' + dateTime(record.createdAt) + '　位置：' + record.dir),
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
      const [errorsByPath, setErrorsByPath] = useState({});
      const [globalError, setGlobalError] = useState(null);
      const [busy, setBusy] = useState(null);
      const [pendingFix, setPendingFix] = useState(null);
      const [pendingDelete, setPendingDelete] = useState(null);
      const [records, setRecords] = useState([]);
      const [now, setNow] = useState(Date.now());

      const selected = items.find((item) => item.workspaceId === selectedId) || null;
      const selectedKey = selected ? normPath(selected.path) : '';
      const result = selected ? results[selectedKey] : null;
      const selectedError = selected ? (errorsByPath[selectedKey] || null) : null;
      const selectedRecord = selected
        ? records.find((record) => normPath(record.root) === selectedKey) || null
        : null;
      const pendingFixForSelected = Boolean(selected && pendingFix && normPath(pendingFix) === selectedKey);
      const pendingDeleteForSelected = Boolean(selected && pendingDelete && normPath(pendingDelete) === selectedKey);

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
        setPendingFix((prev) => (prev && normPath(prev) === selectedKey ? prev : null));
        setPendingDelete((prev) => (prev && normPath(prev) === selectedKey ? prev : null));
      }, [selectedKey]);

      useEffect(() => {
        const livePaths = new Set(items.map((item) => normPath(item.path)));
        const prune = (previous) => {
          const keys = Object.keys(previous);
          if (keys.every((key) => livePaths.has(key))) return previous;
          const next = {};
          for (const key of keys) if (livePaths.has(key)) next[key] = previous[key];
          return next;
        };
        setResults(prune);
        setErrorsByPath(prune);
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
            next[normPath(root.path)] = { action, root, at: Date.now(), extra };
          }
          return next;
        });
      }, []);

      const setPathError = useCallback((rootPath, message) => {
        const key = normPath(rootPath);
        if (!key) return;
        setErrorsByPath((previous) => {
          const next = Object.assign({}, previous);
          if (message) next[key] = message;
          else delete next[key];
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
          const singlePath = paths.length === 1 ? paths[0] : null;
          setBusy({ action, paths });
          if (singlePath) setPathError(singlePath, null);
          else setGlobalError(null);
          setPendingFix(null);
          setPendingDelete(null);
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
            const outRoots = (action === 'fix' && value.verify && value.verify.roots) ? value.verify.roots : (value.roots || []);
            const mergedRoots = action === 'fix' && value.verify && value.verify.roots
              ? outRoots.map((r) => {
                  const init = (value.roots || []).find((x) => x && r && normPath(x.path) === normPath(r.path));
                  if (!init || !Array.isArray(init.errors) || init.errors.length === 0) return r;
                  const merged = [...(r.errors || []), ...init.errors].filter((e, i, a) => a.findIndex((o) => (o && o.path) === (e && e.path) && (o && o.message) === (e && e.message)) === i);
                  return Object.assign({}, r, { errors: merged });
                })
              : outRoots;
            merge(mergedRoots, action, action === 'fix' ? value : undefined);
            setErrorsByPath((previous) => {
              const next = Object.assign({}, previous);
              let changed = false;
              for (const r of mergedRoots) {
                const k = r && r.path ? normPath(r.path) : '';
                if (k && k in next) { delete next[k]; changed = true; }
              }
              return changed ? next : previous;
            });
            if (action === 'fix') await loadRecords();
            const errCount = Math.max(Number((value.totals && value.totals.errors) || 0), Number((value.verify && value.verify.errors) || 0), mergedRoots.reduce((n, r) => n + ((r && Array.isArray(r.errors) && r.errors.length) || 0), 0));
            if (value.ok === false || errCount > 0) {
              const warnText = action === 'scan' ? '扫描未完整完成，存在无法读取的目录' : action === 'verify' ? (errCount > 0 ? '校验未完整完成，存在无法读取的目录' : '校验未通过，仍有残留项') : '修复未完全通过校验，请查看详情';
              setStatus({ kind: 'error', text: warnText, started: null });
            } else {
              const rootCount = Array.isArray(value.roots) ? value.roots.length : 0;
              const dirCount = value.totals && Number.isFinite(value.totals.dirs) ? value.totals.dirs : null;
              const suffix = rootCount > 0 ? ` · ${rootCount} 个根目录${dirCount === null ? '' : ` / ${dirCount} 个目录`}` : '';
              setStatus({ kind: 'done', text: `完成${suffix}`, started: null });
            }
            return value;
          } catch (caught) {
            const msg = caught && caught.message ? caught.message : String(caught);
            if (singlePath) setPathError(singlePath, msg);
            else setGlobalError(msg);
            setStatus({ kind: 'error', text: '失败', started: null });
            return null;
          } finally {
            setBusy(null);
          }
        },
        [busy, merge, loadRecords, setPathError],
      );

      const rollback = useCallback(
        async (rootPath) => {
          if (busy || !rootPath) return;
          setBusy({ action: 'rollback', paths: [rootPath] });
          setPathError(rootPath, null);
          setPendingFix(null);
          setPendingDelete(null);
          setStatus({ kind: 'busy', text: '正在回滚', started: Date.now() });
          try {
            const response = await fetch(API, {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ action: 'rollback', path: rootPath }),
            });
            const payload = await response.json();
            if (!response.ok || !payload.ok) {
              const failedList = payload && payload.result && Array.isArray(payload.result.failed) ? payload.result.failed : [];
              const failText = failedList.map((f) => [f && f.path, f && f.message].filter(Boolean).join(': ')).filter(Boolean).join('\n');
              throw new Error(failText || payload.error || payload.stderr || '回滚失败');
            }
            await loadRecords();
            const key = normPath(rootPath);
            setResults((previous) => {
              if (!(key in previous)) return previous;
              const next = Object.assign({}, previous);
              delete next[key];
              return next;
            });
            setStatus({ kind: 'done', text: '已回滚，请重新扫描确认', started: null });
          } catch (caught) {
            setPathError(rootPath, caught && caught.message ? caught.message : String(caught));
            setStatus({ kind: 'error', text: '回滚失败', started: null });
          } finally {
            setBusy(null);
          }
        },
        [busy, loadRecords, setPathError],
      );

      const removeRecord = useCallback(
        async (rootPath) => {
          if (busy || !rootPath) return;
          setBusy({ action: 'delete-record', paths: [rootPath] });
          setPathError(rootPath, null);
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
            setPathError(rootPath, caught && caught.message ? caught.message : String(caught));
            setStatus({ kind: 'error', text: '删除回滚记录失败', started: null });
          } finally {
            setBusy(null);
          }
        },
        [busy, loadRecords, setPathError],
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
              '只处理 Low 完整性标签、S-1-4-* 沙箱授权与 Everyone 的 DENY(DC)；正常授权（包括用户正常的完全控制权限）不会改动。修复前自动备份。',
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

        h(ErrorBox, { message: globalError, marginTop: 10 }),

        h(
          'div',
          { className: 'dsh-fic-layout' },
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
                    result: results[normPath(item.path)],
                    hasRecord: records.some((record) => normPath(record.root) === normPath(item.path)),
                    busy,
                    onSelect: () => setSelectedId(item.workspaceId),
                    onScan: () => {
                      setSelectedId(item.workspaceId);
                      call('scan', [item.path]);
                    },
                    onFix: () => {
                      setSelectedId(item.workspaceId);
                      setPendingFix(item.path);
                      setPendingDelete(null);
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
              error: selectedError,
              pendingFix: pendingFixForSelected,
              pendingDelete: pendingDeleteForSelected,
              busy,
              onFixConfirm: () => {
                if (!selected || !pendingFix || normPath(pendingFix) !== selectedKey) return;
                const target = pendingFix;
                setPendingFix(null);
                call('fix', [target]);
              },
              onFixCancel: () => setPendingFix(null),
              onRollback: () => rollback(selected.path),
              onDeleteAsk: () => setPendingDelete(selected.path),
              onDeleteRecord: () => {
                if (!selected || !pendingDelete || normPath(pendingDelete) !== selectedKey) return;
                removeRecord(pendingDelete);
              },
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
