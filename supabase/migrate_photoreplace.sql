-- =====================================================================
-- DARI: 보강 인증 사진 바꾸기
-- 사진을 제출한 뒤에도 운영진이 확인(출석 처리·반려)하기 전이면,
-- 보강 당일 23:59까지 참가자가 다른 사진으로 바꿀 수 있습니다.
-- Supabase > SQL Editor 에 전체를 붙여 넣고 Run 하세요. 여러 번 실행해도 안전합니다.
-- =====================================================================
create or replace function submit_makeup_photo(p_id uuid, p_path text, p_name text) returns void
language plpgsql security definer set search_path=public as $$
declare m makeups;
begin
  select * into m from makeups where id = p_id;
  if m.id is null or m.pair_id is distinct from my_pair() then raise exception 'not_allowed'; end if;
  if m.status not in ('scheduled','rejected','submitted') then raise exception 'not_submittable'; end if;
  if kst_now() > m.date + time '23:59:59' then raise exception 'deadline_passed'; end if;
  if split_part(p_path, '/', 1) <> m.pair_id::text then raise exception 'bad_path'; end if;
  update makeups set photo_path = p_path, photo_name = p_name, status = 'submitted', submitted_at = kst_now() where id = p_id;
end $$;
grant execute on function submit_makeup_photo(uuid, text, text) to authenticated;
