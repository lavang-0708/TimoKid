-- 0005: Vai trò admin cho web admin (chủ dự án yêu cầu 01/12/2026).
--
-- - Tài khoản thường (phụ huynh): như cũ, chỉ thấy gia đình mình.
-- - Tài khoản admin (bảng app_admins): ĐỌC được dữ liệu mọi gia đình và
--   gửi/sửa/xoá thư + quà cho mọi bé.
-- - Lớp an toàn: quyền admin chỉ bật khi request có header
--   `x-timokid-admin: 1` (chỉ web admin gửi). App trên điện thoại không gửi
--   header này, nên tài khoản admin dùng app vẫn đồng bộ như phụ huynh
--   thường, không tải dữ liệu nhà khác về máy.
-- - Bảng app_admins không có policy nào: người dùng không đọc/ghi trực tiếp
--   được; chỉ hàm SECURITY DEFINER đọc.

create table public.app_admins (
  user_id text primary key,
  email text not null,
  created_at timestamptz not null default now()
);
alter table public.app_admins enable row level security;

-- Có phải admin (không xét header) – web dùng để hiện/ẩn menu.
create function public.am_i_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_admins where user_id = auth.user_id());
$$;

-- Quyền admin đang bật cho request này (admin + header của web admin).
create function public.is_app_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_admins where user_id = auth.user_id())
     and coalesce(
           nullif(current_setting('request.headers', true), '')::json ->> 'x-timokid-admin',
           '') = '1';
$$;

-- Danh sách mọi bé kèm email chủ gia đình (chỉ admin).
create function public.admin_children()
returns table (
  id uuid, name text, grade smallint, last_synced_at timestamptz,
  family_id uuid, owner_email text, created_at timestamptz
)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_app_admin() then
    raise exception 'not admin' using errcode = '42501';
  end if;
  return query
    select c.id, c.name, c.grade::smallint, c.last_synced_at, c.family_id,
           u.email::text, c.created_at
    from public.children c
    join public.families f on f.id = c.family_id
    left join neon_auth."user" u on u.id::text = f.owner_user_id
    where c.deleted_at is null
    order by u.email, c.created_at;
end;
$$;

revoke all on function public.am_i_admin() from public;
revoke all on function public.is_app_admin() from public;
revoke all on function public.admin_children() from public;
grant execute on function public.am_i_admin() to authenticated;
grant execute on function public.is_app_admin() to authenticated;
grant execute on function public.admin_children() to authenticated;

-- Admin đọc mọi gia đình.
create policy admin_read on public.families for select to authenticated using (public.is_app_admin());
create policy admin_read on public.children for select to authenticated using (public.is_app_admin());
create policy admin_read on public.attempts for select to authenticated using (public.is_app_admin());
create policy admin_read on public.wallet_ledger for select to authenticated using (public.is_app_admin());
create policy admin_read on public.skill_progress for select to authenticated using (public.is_app_admin());
create policy admin_read on public.review_queue for select to authenticated using (public.is_app_admin());
create policy admin_read on public.daily_sets for select to authenticated using (public.is_app_admin());
create policy admin_read on public.settings for select to authenticated using (public.is_app_admin());
create policy admin_read on public.inventory for select to authenticated using (public.is_app_admin());
create policy admin_read on public.pets for select to authenticated using (public.is_app_admin());
create policy admin_read on public.arena_attempts for select to authenticated using (public.is_app_admin());

-- Admin gửi/sửa/xoá thư + quà cho mọi bé; family_id phải đúng nhà của bé
-- (để app của nhà đó nhận được và claim_message chạy đúng).
create policy admin_all on public.messages for all to authenticated
  using (public.is_app_admin())
  with check (
    public.is_app_admin()
    and exists (
      select 1 from public.children c
      where c.id = child_id and c.family_id = messages.family_id and c.deleted_at is null
    )
  );

-- Admin được thêm TRỰC TIẾP trên DB (không ghi email vào repo công khai):
--   insert into public.app_admins (user_id, email)
--   select id::text, email from neon_auth."user" where email = '<email admin>';
