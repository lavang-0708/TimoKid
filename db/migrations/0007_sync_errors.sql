-- 0007: app ghi lại lỗi đồng bộ để phía quản trị xem được mà không cần
-- chụp màn hình máy của bé. Mỗi lỗi một dòng, nội dung đã rút gọn.
create table if not exists public.sync_errors (
  id          uuid primary key default gen_random_uuid(),
  family_id   uuid not null references public.families(id) on delete cascade,
  child_id    uuid references public.children(id) on delete cascade,
  step        text not null check (char_length(step) between 1 and 60),
  message     text not null check (char_length(message) between 1 and 500),
  app_version text check (app_version is null or char_length(app_version) <= 30),
  created_at  timestamptz not null default now()
);

create index if not exists sync_errors_family_created_idx
  on public.sync_errors (family_id, created_at desc);

alter table public.sync_errors enable row level security;

grant select, insert on public.sync_errors to authenticated;

-- Phụ huynh: chỉ ghi và đọc lỗi của gia đình mình; bé (nếu có) phải thuộc gia đình đó.
create policy sync_errors_own_insert on public.sync_errors
  for insert to authenticated
  with check (
    family_id = public.current_family_id()
    and (child_id is null or exists (
      select 1 from public.children c
      where c.id = child_id and c.family_id = sync_errors.family_id))
  );

create policy sync_errors_own_select on public.sync_errors
  for select to authenticated
  using (family_id = public.current_family_id());

-- Admin (trang web, có header x-timokid-admin) xem được mọi gia đình.
create policy admin_read on public.sync_errors
  for select to authenticated
  using (public.is_app_admin());
