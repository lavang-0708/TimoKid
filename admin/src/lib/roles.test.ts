import { describe, expect, it } from 'vitest';
import { NeonHttp } from './http';
import { amIAdmin, loadSession, sendMessage, sendMessageToAll, type Child } from './data';
import { activePetLabel, visibleTabs } from './labels';

interface Call { url: string; method: string; headers: Record<string, string>; body: unknown }
const FAM = 'fam-own';
const kidsAll: Child[] = [
  { id: 'c1', name: 'An', grade: 2, last_synced_at: null, family_id: FAM, owner_email: 'a@x.vn' },
  { id: 'c2', name: 'Bo', grade: 3, last_synced_at: null, family_id: 'fam-2', owner_email: 'b@x.vn' },
];

function mk(opts: { admin?: boolean | 'error'; allFails?: boolean } = {}) {
  const calls: Call[] = [];
  const fetchImpl = (async (url: string, init: RequestInit = {}) => {
    calls.push({ url, method: init.method ?? 'GET', headers: (init.headers ?? {}) as Record<string, string>, body: init.body ? JSON.parse(String(init.body)) : undefined });
    const j = (status: number, json?: unknown) => new Response(json === undefined ? '' : JSON.stringify(json), { status });
    if (url.endsWith('/token')) return j(200, { token: 'a.' + btoa(JSON.stringify({ exp: 4e9 })) + '.c' });
    if (url.endsWith('rpc/am_i_admin')) return opts.admin === 'error' ? j(404, { message: 'nope' }) : j(200, opts.admin === true);
    if (url.endsWith('rpc/ensure_family')) return j(200, { id: FAM, owner_user_id: 'u', display_name: '' });
    if (url.endsWith('rpc/admin_children')) return opts.allFails ? j(403, { message: 'not admin' }) : j(200, kidsAll);
    if (url.includes('/children?')) return j(200, [kidsAll[0]]);
    if (url.endsWith('/messages') && init.headers && (init.headers as Record<string, string>).Prefer === 'return=representation') return j(201, [{ id: 'm1' }]);
    return j(201);
  }) as typeof fetch;
  const http = new NeonHttp({ fetchImpl, authUrl: 'https://auth.test', apiUrl: 'https://api.test' });
  return { http, calls, api: calls };
}
const dataCalls = (c: Call[]) => c.filter((x) => x.url.startsWith('https://api.test'));

describe('vai trò', () => {
  it('am_i_admin: true, false, lỗi -> false', async () => {
    expect(await amIAdmin(mk({ admin: true }).http)).toBe(true);
    expect(await amIAdmin(mk({ admin: false }).http)).toBe(false);
    expect(await amIAdmin(mk({ admin: 'error' }).http)).toBe(false);
  });
  it('tab theo vai trò', () => {
    expect(visibleTabs(false).map((t) => t.label)).toEqual(['Thống kê', 'Dạng bài', 'Đề tự soạn']);
    expect(visibleTabs(true).map((t) => t.label)).toContain('Thư và quà');
    expect(visibleTabs(true).map((t) => t.label)).toContain('Cài đặt');
  });
  it('header chỉ gửi khi là admin', async () => {
    const u = mk({ admin: false });
    const s = await loadSession(u.http);
    expect(s.isAdmin).toBe(false);
    expect(dataCalls(u.calls).every((c) => !('x-timokid-admin' in c.headers))).toBe(true);
    const a = mk({ admin: true });
    const sa = await loadSession(a.http);
    expect(sa.isAdmin).toBe(true);
    expect(sa.kids).toHaveLength(2);
    const after = dataCalls(a.calls).filter((c) => !c.url.endsWith('rpc/am_i_admin'));
    expect(after.length).toBeGreaterThan(0);
    expect(after.every((c) => c.headers['x-timokid-admin'] === '1')).toBe(true);
  });
  it('admin_children lỗi: dùng bé của mình + cảnh báo', async () => {
    const a = mk({ admin: true, allFails: true });
    const s = await loadSession(a.http);
    expect(s.adminWarning).toBe(true);
    expect(s.kids).toEqual([kidsAll[0]]);
  });
});

describe('thư admin', () => {
  const m = { body: 'Chào', giftXu: 5, giftGem: 0, giftItemId: null } as never;
  it('gửi một bé: family_id của bé', async () => {
    const { http, calls } = mk({ admin: true });
    await sendMessage(http, 'c2', m, 'fam-2');
    expect((calls.at(-1)!.body as { family_id: string }).family_id).toBe('fam-2');
  });
  it('gửi tất cả: một POST mảng, family_id từng bé', async () => {
    const { http, calls } = mk({ admin: true });
    const n = await sendMessageToAll(http, kidsAll, m);
    expect(n).toBe(2);
    const posts = calls.filter((c) => c.url.endsWith('/messages'));
    expect(posts).toHaveLength(1);
    const body = posts[0].body as { child_id: string; family_id: string }[];
    expect(body.map((b) => [b.child_id, b.family_id])).toEqual([['c1', FAM], ['c2', 'fam-2']]);
  });
});

describe('dòng thú cưng', () => {
  it('thú đang nuôi', () => {
    expect(activePetLabel([{ species: 'cat', stage_seen: 'teen', hatched: true, active: true }])).toBe('Mèo Mũm Mĩm, tuổi nhỡ');
    expect(activePetLabel([{ species: 'dog', stage_seen: 'egg', hatched: false, active: true }])).toBe('Chó Tinh Anh, trứng');
  });
  it('không có', () => {
    expect(activePetLabel([])).toBe('Chưa có thú cưng');
    expect(activePetLabel(null)).toBe('Chưa có thú cưng');
    expect(activePetLabel([{ species: 'cat', stage_seen: 'teen', hatched: true, active: false }])).toBe('Chưa có thú cưng');
  });
});
