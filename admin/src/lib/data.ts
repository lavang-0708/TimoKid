// Truy vấn Data API cho từng màn hình. Mọi hàm nhận `NeonHttp` để chạy được
// cả trong trình duyệt lẫn trong kiểm thử Node.
import type { NeonHttp } from './http';
import { ApiError } from './http';
import {
  buildCharacterView,
  countFullyDoneSets,
  dayRange,
  formStatsByStrand,
  summarizeArena,
  summarizeCustomUsage,
  summarizeStats,
  sumBalances,
  TEST_WALLET_REASONS,
  type ArenaSummary,
  type CustomUsage,
  vnStartOfDay,
  weakForms,
  type AttemptLite,
  type CharacterView,
  type DailyStatRow,
  type StatsSummary,
  type StrandFormStats,
  type ValidMessage,
  type WeakForm,
} from './logic';
import { chunk, IMPORT_BATCH, type CustomQuestionInput } from './customQuestions';
import { ALL_FORM_IDS, REWARD_FIELDS, STRANDS, type Strand } from './labels';

export interface Family {
  id: string;
  owner_user_id: string;
  display_name: string;
}

export interface Child {
  id: string;
  name: string;
  grade: number;
  last_synced_at: string | null;
  /** Chỉ có khi lấy từ admin_children. */
  family_id?: string;
  owner_email?: string | null;
}

export interface SkillRow {
  scope: 'strand' | 'form';
  key: string;
  rung: number | null;
  mastered: boolean;
  mastered_at: string | null;
}

export interface ReviewRow {
  id: string;
  form_id: string;
  rung: number;
  due_date: string;
  correct_streak: number;
}

export interface MessageRow {
  id: string;
  body: string;
  gift_xu: number;
  gift_gem: number;
  gift_item_id: string | null;
  opened_at: string | null;
  claimed_at: string | null;
  created_at: string;
}

export interface SettingRow {
  id: string;
  value: unknown;
}

const enc = encodeURIComponent;
const PAGE = 1000;

/** Đọc hết các trang (PostgREST giới hạn số dòng mỗi lần). */
async function getAll<T>(http: NeonHttp, path: string): Promise<T[]> {
  const out: T[] = [];
  for (let offset = 0; ; offset += PAGE) {
    const { data } = await http.api<T[]>(`${path}&limit=${PAGE}&offset=${offset}`);
    out.push(...data);
    if (data.length < PAGE) return out;
  }
}

export async function ensureFamily(http: NeonHttp): Promise<Family> {
  const { data } = await http.api<Family | Family[]>('rpc/ensure_family', {
    method: 'POST',
    body: { p_display_name: '' },
    retry: true,
  });
  return Array.isArray(data) ? data[0] : data;
}

export async function listChildren(http: NeonHttp): Promise<Child[]> {
  const { data } = await http.api<Child[]>(
    'children?select=id,name,grade,last_synced_at&deleted_at=is.null&order=created_at.asc',
  );
  return data;
}

/** Có phải admin không (RPC am_i_admin). Lỗi/404 (migration chưa chạy) -> false. */
export async function amIAdmin(http: NeonHttp): Promise<boolean> {
  try {
    const { data } = await http.api<unknown>('rpc/am_i_admin', { method: 'POST', body: {} });
    return data === true;
  } catch {
    return false;
  }
}

/** Admin: mọi bé của mọi gia đình, kèm email chủ gia đình. */
export async function listAllChildren(http: NeonHttp): Promise<Child[]> {
  const { data } = await http.api<Child[]>('rpc/admin_children', { method: 'POST', body: {} });
  return data;
}

export interface Session {
  isAdmin: boolean;
  familyId: string;
  kids: Child[];
  /** Admin nhưng không lấy được danh sách mọi bé: đang dùng bé của chính mình. */
  adminWarning: boolean;
}

/** Sau đăng nhập: xác định vai trò, bật header admin, tải danh sách bé. */
export async function loadSession(http: NeonHttp): Promise<Session> {
  const isAdmin = await amIAdmin(http);
  http.setAdmin(isAdmin);
  const fam = await ensureFamily(http);
  if (!isAdmin) return { isAdmin, familyId: fam.id, kids: await listChildren(http), adminWarning: false };
  try {
    return { isAdmin, familyId: fam.id, kids: await listAllChildren(http), adminWarning: false };
  } catch {
    return { isAdmin, familyId: fam.id, kids: await listChildren(http), adminWarning: true };
  }
}

/** Sửa tên và lớp của bé. `updated_at` mới để app (trigger keep_newest) nhận bản này về. */
export async function updateChild(http: NeonHttp, id: string, v: { name: string; grade: number }): Promise<void> {
  await http.api(`children?id=eq.${enc(id)}`, {
    method: 'PATCH',
    body: { name: v.name, grade: v.grade, updated_at: new Date().toISOString() },
  });
}

// ---------------------------------------------------------- thống kê

export interface StatsData {
  days: string[];
  summary: StatsSummary;
  doneDays: number;
  strandRung: Partial<Record<Strand, number>>;
  balances: { xu: number; gem: number };
}

/** Bảng chưa có trên server (migration chưa chạy): coi như không có dữ liệu. */
function isMissingTable(e: unknown): boolean {
  return e instanceof ApiError && (e.status === 404 || e.code === 'PGRST205' || e.code === '42P01');
}

/** Gọi `fn`; bảng chưa tồn tại thì trả `null` (màn hình hiện "chưa có dữ liệu"). */
async function orMissing<T>(fn: () => Promise<T>): Promise<T | null> {
  try {
    return await fn();
  } catch (e) {
    if (isMissingTable(e)) return null;
    throw e;
  }
}

export interface PetRow {
  species: string;
  xp: number;
  stage_seen: 'egg' | 'newborn' | 'teen' | 'adult';
  hatched: boolean;
  active: boolean;
}

export interface ExtrasData {
  /** null = server chưa có bảng `pets`. */
  pets: PetRow[] | null;
  /** null = server chưa có bảng `arena_attempts`. */
  arena: ArenaSummary | null;
  /** Số sticker = số dạng bài bé đã thành thạo. */
  stickers: number;
  custom: CustomUsage;
  /** Số câu tự soạn đang bật áp dụng cho bé; null = server chưa có bảng. */
  customActive: number | null;
}

/** Dữ liệu thêm cho màn Thống kê: pet, đấu trường, sticker, đề tự soạn. */
export async function loadExtras(http: NeonHttp, childId: string): Promise<ExtrasData> {
  const c = enc(childId);
  const [pets, arena, mastered, customAttempts, customQs] = await Promise.all([
    orMissing(() => getAll<PetRow>(http, `pets?child_id=eq.${c}&select=species,xp,stage_seen,hatched,active&order=created_at.asc`)),
    orMissing(() => getAll<{ mode: string; medal: string; score: number; gems_awarded: number }>(http, `arena_attempts?child_id=eq.${c}&select=mode,medal,score,gems_awarded&order=created_at.desc`)),
    getAll<{ key: string }>(http, `skill_progress?child_id=eq.${c}&scope=eq.form&mastered=is.true&select=key`),
    getAll<{ form_id: string; correct_first_try: boolean }>(http, `attempts?child_id=eq.${c}&form_id=like.custom:*&select=form_id,correct_first_try`),
    orMissing(() => getAll<{ id: string; active: boolean; child_id: string | null }>(http, `custom_questions?select=id,active,child_id&active=is.true`)),
  ]);
  return {
    pets,
    arena: arena ? summarizeArena(arena) : null,
    stickers: new Set(mastered.map((m) => m.key)).size,
    custom: summarizeCustomUsage(customAttempts),
    customActive: customQs ? customQs.filter((q) => q.child_id === null || q.child_id === childId).length : null,
  };
}

/** Số dư xu/kim cương từ sổ ví, không tính xu/kim cương tặng của bản thử. */
export async function loadBalances(http: NeonHttp, childId: string): Promise<{ xu: number; gem: number }> {
  const rows = await getAll<{ currency: string; amount: number; reason: string }>(
    http,
    `wallet_ledger?child_id=eq.${enc(childId)}&reason=not.in.(${TEST_WALLET_REASONS.join(',')})&select=currency,amount,reason`,
  );
  return sumBalances(rows);
}

export async function loadStats(http: NeonHttp, childId: string, rangeDays: number, now: number = Date.now()): Promise<StatsData> {
  const days = dayRange(rangeDays, now);
  const from = days[0];
  const c = enc(childId);
  const [rows, sets, skills, balances] = await Promise.all([
    getAll<DailyStatRow>(http, `child_daily_stats?child_id=eq.${c}&day=gte.${from}&select=day,strand,questions,correct_first_try,duration_ms`),
    getAll<{ date: string }>(http, `daily_sets?child_id=eq.${c}&date=gte.${from}&completed=is.true&select=date`),
    getAll<SkillRow>(http, `skill_progress?child_id=eq.${c}&scope=eq.strand&select=scope,key,rung,mastered,mastered_at`),
    loadBalances(http, childId),
  ]);
  const strandRung: Partial<Record<Strand, number>> = {};
  for (const s of skills) {
    if ((STRANDS as readonly string[]).includes(s.key) && s.rung !== null) strandRung[s.key as Strand] = s.rung;
  }
  return {
    days,
    summary: summarizeStats(rows, days),
    doneDays: new Set(sets.map((s) => s.date).filter((d) => d >= from && d <= days[days.length - 1])).size,
    strandRung,
    balances,
  };
}

// ---------------------------------------------------------- dạng bài

export interface FormsData {
  mastered: SkillRow[];
  weak: WeakForm[];
  /** Thống kê từng dạng theo mảng, gồm cả dạng chưa làm. */
  byStrand: StrandFormStats[];
  review: ReviewRow[];
}

export async function loadForms(http: NeonHttp, childId: string, rangeDays: number, now: number = Date.now()): Promise<FormsData> {
  const c = enc(childId);
  const from = enc(vnStartOfDay(dayRange(rangeDays, now)[0]));
  const [mastered, attempts, review] = await Promise.all([
    getAll<SkillRow>(http, `skill_progress?child_id=eq.${c}&scope=eq.form&mastered=is.true&select=scope,key,rung,mastered,mastered_at&order=mastered_at.desc.nullslast`),
    getAll<AttemptLite>(http, `attempts?child_id=eq.${c}&created_at=gte.${from}&select=form_id,correct_first_try`),
    getAll<ReviewRow>(http, `review_queue?child_id=eq.${c}&deleted_at=is.null&select=id,form_id,rung,due_date,correct_streak&order=due_date.asc`),
  ]);
  return { mastered, weak: weakForms(attempts), byStrand: formStatsByStrand(attempts, ALL_FORM_IDS), review };
}

// ---------------------------------------------------------- thư và quà

export async function listMessages(http: NeonHttp, childId: string): Promise<MessageRow[]> {
  const { data } = await http.api<MessageRow[]>(
    `messages?child_id=eq.${enc(childId)}&select=id,body,gift_xu,gift_gem,gift_item_id,opened_at,claimed_at,created_at&order=created_at.desc&limit=100`,
  );
  return data;
}

/** `familyId` chỉ truyền khi admin gửi cho bé nhà khác (mặc định DB là gia đình của người gửi). */
export async function sendMessage(http: NeonHttp, childId: string, m: ValidMessage, familyId?: string): Promise<MessageRow> {
  const { data } = await http.api<MessageRow[]>('messages', {
    method: 'POST',
    headers: { Prefer: 'return=representation' },
    body: { child_id: childId, ...(familyId ? { family_id: familyId } : {}), ...m },
  });
  return data[0];
}

/** Admin: một thư cho mỗi bé, một lần POST (mảng). Trả số thư đã gửi. */
export async function sendMessageToAll(http: NeonHttp, kids: Child[], m: ValidMessage): Promise<number> {
  const targets = kids.filter((k) => k.family_id);
  if (targets.length === 0) return 0;
  await http.api('messages', {
    method: 'POST',
    headers: { Prefer: 'return=minimal' },
    body: targets.map((k) => ({ child_id: k.id, family_id: k.family_id, ...m })),
  });
  return targets.length;
}

/** Xóa thư chưa mở. Trả false nếu thư đã được bé mở (không xóa). */
export async function deleteUnopenedMessage(http: NeonHttp, id: string): Promise<boolean> {
  const { data } = await http.api<{ id: string }[]>(`messages?id=eq.${enc(id)}&opened_at=is.null&claimed_at=is.null`, {
    method: 'DELETE',
    headers: { Prefer: 'return=representation' },
  });
  return data.length > 0;
}

// ---------------------------------------------------------- cài đặt

export type AnswerLock = Partial<Record<Strand, 'choice' | 'number' | null>>;
export type Rewards = Record<string, number>;

export async function getSetting(http: NeonHttp, childId: string, key: string): Promise<SettingRow | null> {
  const { data } = await http.api<SettingRow[]>(`settings?child_id=eq.${enc(childId)}&key=eq.${enc(key)}&select=id,value`);
  return data[0] ?? null;
}

/**
 * Ghi một cài đặt của bé. Chỉ mục duy nhất của `settings` là chỉ mục biểu thức
 * nên không dùng on_conflict được: đọc theo child_id + key rồi PATCH theo id,
 * chưa có thì POST.
 */
export async function saveSetting(http: NeonHttp, childId: string, key: string, value: unknown): Promise<void> {
  for (let attempt = 0; attempt < 2; attempt++) {
    const row = await getSetting(http, childId, key);
    const now = new Date().toISOString();
    try {
      if (row) {
        await http.api(`settings?id=eq.${enc(row.id)}`, { method: 'PATCH', body: { value, updated_at: now } });
      } else {
        await http.api('settings', { method: 'POST', body: { child_id: childId, key, value } });
      }
      return;
    } catch (e) {
      // Hai nơi cùng tạo một lúc: lần POST thua bị lỗi trùng (409), thử lại bằng PATCH.
      if (!(e instanceof ApiError && e.status === 409 && attempt === 0)) throw e;
    }
  }
}

export interface SettingsData {
  lock: AnswerLock;
  rewards: Rewards;
}

export function defaultRewards(): Rewards {
  return Object.fromEntries(REWARD_FIELDS.map((f) => [f.key, f.def]));
}

export async function loadSettings(http: NeonHttp, childId: string): Promise<SettingsData> {
  const [lock, rewards] = await Promise.all([
    getSetting(http, childId, 'answer_type_lock'),
    getSetting(http, childId, 'rewards'),
  ]);
  const lockObj = isObj(lock?.value) ? (lock!.value as AnswerLock) : {};
  const rw = defaultRewards();
  if (isObj(rewards?.value)) {
    for (const [k, v] of Object.entries(rewards!.value as Record<string, unknown>)) {
      if (typeof v === 'number') rw[k] = v;
    }
  }
  return { lock: lockObj, rewards: rw };
}

function isObj(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}


// ---------------------------------------------------- nhân vật và pet

const CHARACTER_KEYS = [
  'character_profile',
  'kid_head_accessory',
  'kid_glasses',
  'kid_white_shoes',
  'kid_backpack',
  'selected_egg',
  'egg_hatched',
];

/** Chỉ đọc. Trả null nếu app chưa đồng bộ dòng settings nào của nhân vật/pet. */
export async function loadCharacter(http: NeonHttp, childId: string): Promise<CharacterView | null> {
  const c = enc(childId);
  const [rows, sets] = await Promise.all([
    getAll<{ key: string; value: unknown }>(http, `settings?child_id=eq.${c}&key=in.(${CHARACTER_KEYS.join(',')})&select=key,value`),
    getAll<{ stage_status: unknown }>(http, `daily_sets?child_id=eq.${c}&select=stage_status`),
  ]);
  const settings: Record<string, unknown> = {};
  for (const r of rows) settings[r.key] = r.value;
  return buildCharacterView(settings, countFullyDoneSets(sets));
}


// ------------------------------------------------------------ đề tự soạn

export interface CustomQuestionRow extends CustomQuestionInput {
  id: string;
  /** null = áp dụng cho mọi bé của gia đình. */
  child_id: string | null;
  created_at: string;
  updated_at: string;
}

const CQ_SELECT =
  'id,child_id,strand,rung,grade,text_vi,text_en,answer,choices,explanation_vi,active,created_at,updated_at';

export async function listCustomQuestions(http: NeonHttp): Promise<CustomQuestionRow[]> {
  return getAll<CustomQuestionRow>(http, `custom_questions?select=${CQ_SELECT}&order=created_at.desc`);
}

/** Thêm một câu (không có `id`) hoặc sửa câu đã có (có `id`). */
export async function saveCustomQuestion(
  http: NeonHttp,
  q: { id?: string; childId: string | null; input: CustomQuestionInput },
): Promise<void> {
  const body = { child_id: q.childId, ...q.input };
  if (q.id) {
    await http.api(`custom_questions?id=eq.${enc(q.id)}`, {
      method: 'PATCH',
      body: { ...body, updated_at: new Date().toISOString() },
    });
  } else {
    await http.api('custom_questions', { method: 'POST', body });
  }
}

/** Bật hoặc tắt một câu (tắt thì app không đưa vào đề nữa; không xóa hẳn). */
export async function setCustomQuestionActive(http: NeonHttp, id: string, active: boolean): Promise<void> {
  await http.api(`custom_questions?id=eq.${enc(id)}`, {
    method: 'PATCH',
    body: { active, updated_at: new Date().toISOString() },
  });
}

export interface ImportProgress {
  done: number;
  total: number;
}

/**
 * Nhập nhiều câu theo lô IMPORT_BATCH. Mỗi lô là một lần gửi (một lệnh
 * INSERT nên cả lô cùng thành công hoặc cùng thất bại). Lỗi giữa chừng thì
 * dừng và ném lỗi kèm số câu đã nhập (`imported`) để bố/mẹ biết còn thiếu.
 */
export async function importCustomQuestions(
  http: NeonHttp,
  childId: string | null,
  inputs: CustomQuestionInput[],
  onProgress?: (p: ImportProgress) => void,
): Promise<number> {
  let imported = 0;
  for (const batch of chunk(inputs, IMPORT_BATCH)) {
    try {
      await http.api('custom_questions', {
        method: 'POST',
        headers: { Prefer: 'return=minimal' },
        body: batch.map((q) => ({ child_id: childId, ...q })),
      });
    } catch (e) {
      throw new ImportError(imported, e);
    }
    imported += batch.length;
    onProgress?.({ done: imported, total: inputs.length });
  }
  return imported;
}

export class ImportError extends Error {
  constructor(
    readonly imported: number,
    readonly cause: unknown,
  ) {
    super(`Nhập dừng sau ${imported} câu`);
  }
}
