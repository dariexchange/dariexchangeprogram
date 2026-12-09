-- =====================================================================
-- DARI: 보강 시작 시간 제한 — 한국 16:00~22:00 (알제리 08:00~14:00)
-- (같은 팀·같은 회차 중복 신청 차단도 함께 포함)
-- Supabase > SQL Editor 에 전체를 붙여 넣고 Run 하세요. 데이터는 바뀌지 않습니다.
-- =====================================================================
create or replace function request_makeup(p_round int, p_date date, p_time time) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_me uuid := my_pid(); v_pair pairs; v_start timestamp; v_when timestamp; v_id uuid;
begin
  if v_me is null then raise exception 'not_participant'; end if;
  select * into v_pair from pairs where v_me in (kr_id, dz_id);
  if v_pair.id is null then raise exception 'no_pair'; end if;
  -- 1인 1회: 내가 신청한 보강이 취소되지 않고 남아 있으면 불가 (파트너가 신청한 보강은 제외)
  if exists (select 1 from makeups where requested_by = v_me and status <> 'cancelled') then
    raise exception 'already_requested';
  end if;
  -- 한 팀은 같은 회차에 보강을 하나만 (취소·결석 처리된 보강은 제외)
  if exists (select 1 from makeups where pair_id = v_pair.id and round = p_round and status not in ('cancelled','absent')) then
    raise exception 'round_taken';
  end if;
  if p_time < time '16:00' or p_time > time '22:00' then raise exception 'bad_hour'; end if;
  v_start := session_start(v_pair.id, p_round);
  if v_start is null then raise exception 'no_session'; end if;
  if kst_now() >= v_start - interval '3 hours' then raise exception 'deadline_passed'; end if;
  v_when := p_date + p_time;
  if not (v_when > kst_now() and v_when < next_session(v_pair.id, p_round)) then raise exception 'out_of_window'; end if;
  if exists (select 1 from attendance where participant_id = v_me and round = p_round) then
    raise exception 'already_recorded';
  end if;
  insert into makeups(pair_id, round, requested_by, date, time) values (v_pair.id, p_round, v_me, p_date, p_time)
  returning id into v_id;
  insert into attendance(participant_id, round, s, n) values (v_pair.kr_id, p_round, 'M', ''), (v_pair.dz_id, p_round, 'M', '')
  on conflict (participant_id, round) do update set s = 'M', n = '';
  return v_id;
end $$;

create or replace function reschedule_makeup(p_id uuid, p_date date, p_time time) returns void
language plpgsql security definer set search_path=public as $$
declare m makeups; v_until timestamp; v_when timestamp := p_date + p_time;
begin
  select * into m from makeups where id = p_id;
  if m.id is null or m.pair_id is distinct from my_pair() then raise exception 'not_allowed'; end if;
  if m.status <> 'scheduled' then raise exception 'not_cancellable'; end if;
  v_until := next_session(m.pair_id, m.round);
  if kst_now() >= v_until then raise exception 'deadline_passed'; end if;
  if not (v_when > kst_now() and v_when < v_until) then raise exception 'out_of_window'; end if;
  if p_time < time '16:00' or p_time > time '22:00' then raise exception 'bad_hour'; end if;
  update makeups set date = p_date, time = p_time, updated_at = kst_now() where id = p_id;
end $$;
