-- 0054 — `updated_at` chỉ đổi khi NỘI DUNG đổi, và giữ ở độ chính xác mili giây.
--
-- Rà soát 2026-11-30:
--   D-05: ghi danh, đánh giá, nộp bài, vào nhóm cập nhật các cột đếm (enrollment_count,
--         rating_*, solver_count/attempt_count/acceptance_rate, member_count). Trigger touch
--         coi đó là "sửa" nên `updated_at` của khoá học/bài code/nhóm nhảy theo hoạt động của
--         học viên: danh mục sắp lại, thẻ "Cập nhật" sai, và admin duyệt dính 409 oan.
--   D-04: cursor phân trang mã hoá `updated_at` bằng ISO (mili giây) nhưng cột giữ micro
--         giây; hai hàng cùng mili giây thì trang sau bỏ sót hàng. Lưu ở mili giây thì
--         cursor so khớp chính xác.
-- Cột đếm theo nội dung (total_chapters/total_lessons) KHÔNG nằm trong danh sách bỏ qua:
-- sửa curriculum là sửa nội dung thật.

BEGIN;

CREATE OR REPLACE FUNCTION fn_touch_updated_at()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  stats CONSTANT text[] := ARRAY['updated_at', 'enrollment_count', 'rating_count', 'rating_avg',
                                 'solver_count', 'attempt_count', 'acceptance_rate', 'member_count',
                                 'last_activity_at'];
BEGIN
  -- Chỉ cột thống kê đổi: giữ nguyên `updated_at` (kể cả khi lệnh tự đặt nó, như lượt chuẩn
  -- hoá bên dưới).
  IF (to_jsonb(NEW) - stats) = (to_jsonb(OLD) - stats) THEN
    RETURN NEW;
  END IF;
  NEW.updated_at := date_trunc('milliseconds', now());
  RETURN NEW;
END;
$$;

ALTER TABLE courses      ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());
ALTER TABLE exercises    ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());
ALTER TABLE roadmaps     ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());
ALTER TABLE articles     ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());
ALTER TABLE study_groups ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());
ALTER TABLE users        ALTER COLUMN updated_at SET DEFAULT date_trunc('milliseconds', now());

-- Chuẩn hoá giá trị cũ về mili giây. Trigger mới thấy chỉ `updated_at` đổi nên giữ giá trị
-- lệnh đặt, không nhảy sang now().
UPDATE courses      SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);
UPDATE exercises    SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);
UPDATE roadmaps     SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);
UPDATE articles     SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);
UPDATE study_groups SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);
UPDATE users        SET updated_at = date_trunc('milliseconds', updated_at) WHERE updated_at <> date_trunc('milliseconds', updated_at);

COMMIT;
