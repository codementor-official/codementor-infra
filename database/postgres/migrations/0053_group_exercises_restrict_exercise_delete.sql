-- 0053 — xoá bài code không được âm thầm xoá bài tập đã giao cho nhóm.
--
-- group_exercises.exercise_id là ON DELETE CASCADE: tác giả xoá một bài đã archived thì mọi
-- bài tập nhóm dùng bài đó (kể cả trong workspace riêng tư của người khác) cùng assignments
-- của chúng biến mất, API trả 204 (rà soát 2026-11-30, lỗi A-03/E-04).
--
-- exercise-service giờ kiểm trước và trả 409 kèm danh sách. Đây là lưới cuối cho mọi lối xoá
-- khác (script, ghi đồng thời). Purge bài tập nhóm vẫn chạy: nó xoá group_exercises TRƯỚC rồi
-- mới xoá bài riêng của nhóm.

BEGIN;

ALTER TABLE group_exercises
  DROP CONSTRAINT group_exercises_exercise_id_fkey,
  ADD CONSTRAINT group_exercises_exercise_id_fkey
    FOREIGN KEY (exercise_id) REFERENCES exercises(id) ON DELETE RESTRICT;

COMMIT;
