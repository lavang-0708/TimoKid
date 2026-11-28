-- 0004: Bảng vinh danh (xếp hạng giữa mọi người chơi).
--
-- Không thêm bảng mới: tính từ dữ liệu đã đồng bộ.
--   tầng tháp  = số tầng đã qua lần đầu (wallet_ledger reason 'tower_clear',
--                mỗi tầng một ref_id 'tower:<child>:<strand>:<floor>')
--   sao        = số câu đúng ngay lần đầu (attempts.correct_first_try)
--   đấu trường = tổng điểm các lượt đấu (arena_attempts.score)
--   xu / gem   = 'all': số dư hiện tại; 'week': số kiếm được trong tuần
-- Dòng thử nghiệm (test_grant/test_topup/test_cleanup) không bao giờ tính.
-- Tuần bắt đầu thứ Hai 00:00 giờ Việt Nam.
--
-- Hàm SECURITY DEFINER chỉ trả tên nhân vật (children.name) + các số trên +
-- cờ is_me (người chơi thuộc gia đình đang đăng nhập). Không trả email,
-- id gia đình hay id người chơi của gia đình khác.

create or replace function public.leaderboard(
  p_board text,            -- 'achievement' | 'arena' | 'xu' | 'gem'
  p_period text,           -- 'week' | 'all'
  p_limit integer default 50
)
returns table (
  rank bigint,
  name text,
  is_me boolean,
  floors bigint,
  stars bigint,
  arena bigint,
  xu bigint,
  gem bigint
)
language sql stable security definer set search_path = public as $$
  with bounds as (
    select case when p_period = 'week'
             then (date_trunc('week', now() at time zone 'Asia/Ho_Chi_Minh')
                   at time zone 'Asia/Ho_Chi_Minh')
             else '-infinity'::timestamptz end as since
  ),
  kids as (
    select c.id, c.name,
      coalesce(c.family_id = public.current_family_id(), false) as is_me
    from children c
    where c.deleted_at is null
  ),
  tower as (
    select w.child_id, count(distinct w.ref_id) as n
    from wallet_ledger w, bounds b
    where w.reason = 'tower_clear' and w.currency = 'xu' and w.created_at >= b.since
    group by w.child_id
  ),
  star as (
    select a.child_id, count(*) as n
    from attempts a, bounds b
    where a.correct_first_try and a.created_at >= b.since
    group by a.child_id
  ),
  ar as (
    select r.child_id, sum(r.score)::bigint as n
    from arena_attempts r, bounds b
    where r.created_at >= b.since
    group by r.child_id
  ),
  money as (
    select w.child_id,
      sum(case when w.currency = 'xu' and (p_period <> 'week' or w.amount > 0)
               then w.amount else 0 end)::bigint as xu,
      sum(case when w.currency = 'gem' and (p_period <> 'week' or w.amount > 0)
               then w.amount else 0 end)::bigint as gem
    from wallet_ledger w, bounds b
    where w.reason not in ('test_grant', 'test_topup', 'test_cleanup')
      and w.created_at >= b.since
    group by w.child_id
  ),
  stats as (
    select k.name, k.is_me,
      coalesce(t.n, 0) as floors, coalesce(s.n, 0) as stars,
      coalesce(a.n, 0) as arena, coalesce(m.xu, 0) as xu, coalesce(m.gem, 0) as gem
    from kids k
    left join tower t on t.child_id = k.id
    left join star s on s.child_id = k.id
    left join ar a on a.child_id = k.id
    left join money m on m.child_id = k.id
  ),
  ranked as (
    select
      rank() over (order by
        case p_board when 'achievement' then floors when 'arena' then arena
                     when 'xu' then xu else gem end desc,
        case when p_board = 'achievement' then stars else 0 end desc,
        case when p_board = 'achievement' then arena else 0 end desc
      ) as rank,
      stats.*
    from stats
    where case p_board
            when 'achievement' then floors + stars + arena > 0
            when 'arena' then arena > 0
            when 'xu' then xu > 0
            else gem > 0 end
  )
  select rank, name, is_me, floors, stars, arena, xu, gem
  from ranked
  where p_board in ('achievement', 'arena', 'xu', 'gem')
    and p_period in ('week', 'all')
    and (rank <= least(greatest(coalesce(p_limit, 50), 1), 100) or is_me)
  order by rank, name;
$$;

revoke all on function public.leaderboard(text, text, integer) from public;
grant execute on function public.leaderboard(text, text, integer) to authenticated;
