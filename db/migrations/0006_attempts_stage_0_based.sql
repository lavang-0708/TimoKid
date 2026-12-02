-- 0006: chặng trong app đánh số từ 0 (0–4), nên `attempts.stage` nhận 0–5.
-- Ràng buộc cũ (1–5) làm server từ chối lượt trả lời ở chặng đầu tiên,
-- khiến cả lượt đồng bộ dừng trước khi tải thư về. Dữ liệu cũ giữ nguyên.
-- Đã áp lên Neon ngày 02/12/2026.
alter table public.attempts drop constraint attempts_stage_check;
alter table public.attempts
  add constraint attempts_stage_check check (stage between 0 and 5);
