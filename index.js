import { execFile } from 'node:child_process';
import { existsSync } from 'node:fs';
import { dirname, isAbsolute, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

export const name = 'dsh-file-integrity-check';

/** Host half: the browser UI calls this route; the PowerShell engine does the ACL work. */
export const inject = ['webServer'];

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), 'scripts', 'DshWorkspaceAcl.ps1');
const MAX_BUFFER = 64 * 1024 * 1024;
const DEFAULT_TIMEOUT_MS = 5 * 60 * 1000;
const LIGHT_TIMEOUT_MS = 30 * 1000;
const WRITE_ACTIONS = new Set(['fix', 'rollback', 'delete-record']);
const LOCAL_APP_DATA = process.env.LOCALAPPDATA || join(process.env.USERPROFILE || '', 'AppData', 'Local');
const BACKUP_ROOT = resolve(LOCAL_APP_DATA, 'dsh-lowlabel-fix');
const BACKUP_PREFIX = BACKUP_ROOT + sep;

function powershellPath() {
  const root = process.env.SystemRoot || process.env.windir;
  if (root) {
    const candidate = join(root, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
    if (existsSync(candidate)) return candidate;
  }
  return 'powershell.exe';
}

function runPowerShell(args, timeoutMs = DEFAULT_TIMEOUT_MS) {
  return new Promise((resolvePromise) => {
    execFile(
      powershellPath(),
      ['-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', SCRIPT, ...args],
      { windowsHide: true, maxBuffer: MAX_BUFFER, timeout: timeoutMs, encoding: 'utf8' },
      (error, stdout, stderr) => {
        resolvePromise({
          ok: !error,
          timedOut: Boolean(error && (error.killed || error.code === 'ETIMEDOUT')),
          timeoutMs,
          code: error && typeof error.code === 'number' ? error.code : 0,
          stdout: stdout || '',
          stderr: stderr || '',
          message: error ? error.message : null,
        });
      },
    );
  });
}

function readJsonBody(req) {
  return new Promise((resolvePromise, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > 1024 * 1024) {
        reject(new Error('请求体过大'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const text = Buffer.concat(chunks).toString('utf8').trim();
        resolvePromise(text ? JSON.parse(text) : {});
      } catch (error) {
        reject(new Error('请求体不是合法 JSON'));
      }
    });
    req.on('error', reject);
  });
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.end(body);
}

function normalizePaths(input, checkExists = existsSync) {
  const raw = Array.isArray(input) ? input : input ? [input] : [];
  const paths = [];
  for (const value of raw) {
    if (typeof value !== 'string' || !value.trim()) continue;
    const candidate = value.trim();
    if (!isAbsolute(candidate)) throw new Error(`只接受绝对路径: ${candidate}`);
    if (!checkExists(candidate)) throw new Error(`路径不存在: ${candidate}`);
    if (!paths.some((item) => item.toLowerCase() === candidate.toLowerCase())) paths.push(candidate);
  }
  if (paths.length === 0) throw new Error('没有可处理的工作区路径');
  return paths;
}

function absolutePath(input) {
  if (typeof input !== 'string' || !input.trim()) throw new Error('缺少路径');
  const candidate = input.trim();
  if (!isAbsolute(candidate)) throw new Error(`只接受绝对路径: ${candidate}`);
  return candidate;
}

function scanArgs(action, paths, deep) {
  const args = ['-Action', action, '-Json'];
  if (paths.length === 1) args.push('-Path', paths[0]);
  else args.push('-Roots', paths.join('|'));
  if (deep) args.push('-Deep');
  if (action === 'fix') args.push('-Apply');
  return args;
}

function parseResult(run) {
  if (run.timedOut) {
    throw new Error(`PowerShell 执行超时（>${Math.round((run.timeoutMs || DEFAULT_TIMEOUT_MS) / 1000)} 秒）`);
  }
  const text = run.stdout.trim();
  if (!text) {
    const detail = run.stderr ? `stderr: ${run.stderr.slice(0, 2000)}` : (run.message || '无附加输出');
    throw new Error(`PowerShell 没有输出 JSON。${detail}`);
  }
  try {
    return JSON.parse(text);
  } catch (error) {
    throw new Error(`无法解析 PowerShell 输出: ${text.slice(0, 1000)}`);
  }
}

export function createHandler(options = {}) {
  const platform = options.platform ?? process.platform;
  const execPs = options.runPowerShell ?? runPowerShell;
  const checkExists = options.existsSync ?? existsSync;
  let activeWriteTask = null;

  return async function handle(req, res) {
    if (platform !== 'win32') {
      sendJson(res, 400, { ok: false, error: '该插件仅支持 Windows 平台' });
      return;
    }
    let acquiredWrite = false;
    try {
      if (req.method === 'GET') {
        sendJson(res, 200, { ok: true, service: 'dsh-file-integrity-check', actions: ['scan', 'fix', 'verify', 'rollback', 'records', 'delete-record'] });
        return;
      }
      if (req.method !== 'POST') {
        sendJson(res, 405, { ok: false, error: '只支持 GET / POST' });
        return;
      }

      const body = await readJsonBody(req);
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        sendJson(res, 400, { ok: false, error: '请求体必须为 JSON 对象' });
        return;
      }
      const action = body.action;

      if (WRITE_ACTIONS.has(action)) {
        if (activeWriteTask) {
          sendJson(res, 409, { ok: false, error: `已有任务正在执行（${activeWriteTask}），请稍后重试` });
          return;
        }
        activeWriteTask = action;
        acquiredWrite = true;
      }

      if (action === 'records') {
        const run = await execPs(['-Action', 'records', '-Json'], LIGHT_TIMEOUT_MS);
        const result = parseResult(run);
        sendJson(res, 200, { ok: Boolean(result.ok), action, result, stderr: run.stderr });
        return;
      }

      if (action === 'delete-record') {
        const target = absolutePath(body.path);
        const run = await execPs(['-Action', 'delete-record', '-Path', target, '-Json'], LIGHT_TIMEOUT_MS);
        const result = parseResult(run);
        sendJson(res, 200, { ok: Boolean(result.ok), action, result, stderr: run.stderr });
        return;
      }

      if (action === 'rollback') {
        if (typeof body.path === 'string' && body.path.trim()) {
          const target = absolutePath(body.path);
          const run = await execPs(['-Action', 'rollback', '-Path', target, '-Json'], DEFAULT_TIMEOUT_MS);
          const result = parseResult(run);
          sendJson(res, 200, { ok: Boolean(result.ok), action, result, stderr: run.stderr });
          return;
        }
        const backupDir = typeof body.backupDir === 'string' ? resolve(body.backupDir) : '';
        const lower = backupDir.toLowerCase();
        if (!backupDir || !(lower === BACKUP_ROOT.toLowerCase() || lower.startsWith(BACKUP_PREFIX.toLowerCase()))) {
          sendJson(res, 400, { ok: false, error: '备份目录不在 %LOCALAPPDATA%\\dsh-lowlabel-fix 下' });
          return;
        }
        if (!checkExists(backupDir)) {
          sendJson(res, 400, { ok: false, error: `备份目录不存在: ${backupDir}` });
          return;
        }
        const run = await execPs(['-Action', 'rollback', '-BackupDir', backupDir, '-Json'], DEFAULT_TIMEOUT_MS);
        const result = parseResult(run);
        sendJson(res, 200, { ok: Boolean(result.ok), action, result, stderr: run.stderr });
        return;
      }

      if (!['scan', 'fix', 'verify'].includes(action)) {
        sendJson(res, 400, { ok: false, error: `未知操作: ${action}` });
        return;
      }

      const paths = normalizePaths(body.paths ?? body.path, checkExists);
      const deep = action !== 'scan' || body.deep !== false;
      const run = await execPs(scanArgs(action, paths, deep), DEFAULT_TIMEOUT_MS);
      const result = parseResult(run);
      sendJson(res, 200, { ok: Boolean(result.ok), action, result, stderr: run.stderr });
    } catch (error) {
      sendJson(res, 500, { ok: false, error: error instanceof Error ? error.message : String(error) });
    } finally {
      if (acquiredWrite) activeWriteTask = null;
    }
  };
}

export function apply(ctx) {
  const handle = createHandler();
  ctx.effect(() =>
    ctx.webServer.register({
      kind: 'prefix',
      path: '/api/dsh-file-integrity-check/v2',
      handler: handle,
    }),
  );
}
