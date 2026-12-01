import type { Child } from '../lib/data';
import { formatVnDateTime, relativeVi } from '../lib/logic';
import { Card, ErrorBox, Spinner } from '../common';

export function SyncLine({ at }: { at: string | null }) {
  return (
    <span className="muted">
      {at ? `Đồng bộ lần cuối: ${formatVnDateTime(at)} (${relativeVi(at)})` : 'Đồng bộ lần cuối: chưa có'}
    </span>
  );
}

export function ChildPicker(props: {
  children: Child[] | null;
  loading: boolean;
  error: unknown;
  onRetry: () => void;
  onPick: (c: Child) => void;
  isAdmin?: boolean;
  warning?: boolean;
}) {
  const { children, loading, error, onRetry, onPick, isAdmin, warning } = props;
  if (loading && !children) return <Spinner />;
  if (error && !children) return <ErrorBox error={error} onRetry={onRetry} />;
  if (!children || children.length === 0) {
    return (
      <Card title="Chưa có hồ sơ bé" tone="lav">
        <p>
          Hồ sơ của bé sẽ xuất hiện sau khi app trên điện thoại của bé đăng nhập bằng cùng tài khoản này và đồng bộ lần đầu.
          Trang này chưa tạo được hồ sơ bé.
        </p>
        <button onClick={onRetry}>Tải lại</button>
      </Card>
    );
  }
  return (
    <>
      <h2>Chọn bé</h2>
      {warning && <div className="banner warn">Không tải được danh sách mọi bé (chưa có quyền admin trên máy chủ). Đang hiện bé của tài khoản này.</div>}
      {groupByOwner(children, !!isAdmin).map((g) => (
        <div key={g.owner}>
          {isAdmin && <div className="muted" style={{ margin: '10px 0 4px' }}>{g.owner}</div>}
          {g.kids.map((c) => (
            <button key={c.id} className="child-btn" onClick={() => onPick(c)}>
              <b style={{ fontSize: '1.15rem' }}>{isAdmin ? `${g.owner} — ${c.name}` : c.name}</b>{' '}
              <span className="pill">Lớp {c.grade}</span>
              <div>
                <SyncLine at={c.last_synced_at} />
              </div>
            </button>
          ))}
        </div>
      ))}
    </>
  );
}

/** Admin: gom bé theo email chủ gia đình (giữ thứ tự RPC); thường: một nhóm. */
export function groupByOwner(kids: Child[], isAdmin: boolean): { owner: string; kids: Child[] }[] {
  if (!isAdmin) return [{ owner: '', kids }];
  const out: { owner: string; kids: Child[] }[] = [];
  for (const k of kids) {
    const owner = k.owner_email || '(không rõ email)';
    const g = out.find((x) => x.owner === owner);
    if (g) g.kids.push(k);
    else out.push({ owner, kids: [k] });
  }
  return out;
}
