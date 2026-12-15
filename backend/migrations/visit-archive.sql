-- 익명 방문 기록 보관표 (2026-12-14)
-- 목적: 수강생 계정을 지워도 관측소 실험 기록이 남게, 계정과 묶이지 않은 사본을 만든다.
-- 계정을 지우면 daily_visits·visit_participants는 ON DELETE CASCADE로 함께 지워진다. 그래서 먼저 옮긴다.
-- 보관표에는 참여자 번호·집단·합류일·날짜·접속 수만 둔다. 이름·계정 id·이메일·대응표는 저장하지 않는다.
-- 개발팀(private.visit_exclusions)은 원래 실험 대상이 아니므로 옮기지 않는다.
-- 관측소(get_visit_experiment)는 이후 이 보관표만 읽는다. 보관일 이후 접속은 관측소에 나오지 않는다.
-- 한 번만 실행한다. 다시 실행하면 표가 이미 있어 실패한다.
-- 되돌리기: 아래 "되돌리기" 블록 참고(함수만 원래대로 돌리면 원본 표를 다시 읽는다).

create table private.visit_archive_meta (
  id boolean primary key default true check (id),
  archived_through date not null,
  archived_at timestamptz not null default now()
);

create table private.visit_archive_participants (
  participant_no smallint primary key check (participant_no > 0),
  cohort smallint not null check (cohort > 0),
  included_from date not null,
  included_until date,
  check (included_until is null or included_until >= included_from)
);

create table private.visit_archive_daily (
  participant_no smallint not null references private.visit_archive_participants(participant_no) on delete cascade,
  visit_date date not null,
  visit_count integer not null check (visit_count > 0),
  primary key (participant_no, visit_date)
);

-- visit_exclusions와 같은 방식: RLS는 켜고 정책은 두지 않으며, 일반 역할에는 권한을 주지 않는다.
alter table private.visit_archive_meta enable row level security;
alter table private.visit_archive_participants enable row level security;
alter table private.visit_archive_daily enable row level security;
revoke all on private.visit_archive_meta, private.visit_archive_participants, private.visit_archive_daily from public, anon, authenticated;

insert into private.visit_archive_meta (archived_through) values ('2026-12-09');

-- 번호는 집단 → 합류일 → 등록 순. 번호와 계정을 잇는 표는 이 문장 안에서만 쓰고 남기지 않는다.
with p as (
  select v.member_id, v.cohort, v.included_from, v.included_until,
    row_number() over (order by v.cohort, v.included_from, v.created_at, v.member_id)::smallint as participant_no
  from public.visit_participants v
  where not exists (select 1 from private.visit_exclusions e where e.member_id = v.member_id)
), people as (
  insert into private.visit_archive_participants (participant_no, cohort, included_from, included_until)
  select participant_no, cohort, included_from, included_until from p
  returning participant_no
)
insert into private.visit_archive_daily (participant_no, visit_date, visit_count)
select p.participant_no, d.visit_date, d.visit_count
from p join public.daily_visits d on d.member_id = p.member_id
where d.visit_date <= '2026-12-09' and d.visit_count > 0;

-- 관측소 통계: 보관표만 읽는다. 응답 모양은 그대로 두어 화면 코드는 바꾸지 않는다.
-- 이름은 '참여자 01' 형식, 키는 'p01' 형식. today는 보관 마지막 날의 다음 날로 돌려
-- 화면이 마지막 날까지를 끝난 날로 보게 한다.
create or replace function private.read_visit_experiment(p_days integer)
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $function$
declare
  last_day date;
  expansion date := '2026-11-06';
  actual_expansion date;
  started date;
  result jsonb;
begin
  if not (private.can_chat() or private.is_instructor()) then raise insufficient_privilege using message='개발팀만 관측소 통계를 볼 수 있습니다.'; end if;
  if p_days is null or p_days < 1 or p_days > 90 then raise invalid_parameter_value using message='조회 기간은 1~90일이어야 합니다.'; end if;
  select least((now() at time zone 'Asia/Seoul')::date, m.archived_through) into last_day from private.visit_archive_meta m;
  last_day := coalesce(last_day, (now() at time zone 'Asia/Seoul')::date);
  select min(p.included_from) into started from private.visit_archive_participants p where p.cohort=1;
  select min(p.included_from) into actual_expansion from private.visit_archive_participants p
    where p.cohort<>1 and p.included_from<=last_day;
  expansion := coalesce(actual_expansion,expansion);
  with people as (
    select p.participant_no, p.cohort, p.included_from, p.included_until,
      '참여자 ' || lpad(p.participant_no::text, 2, '0') as display_name,
      'p' || lpad(p.participant_no::text, 2, '0') as participant_key
    from private.visit_archive_participants p
  ), days as (
    select d::date as day from generate_series(last_day-(p_days-1),last_day,interval '1 day') d
  ), per_person as (
    select d.day as visit_date,p.participant_key,
      case when d.day < p.included_from or (p.included_until is not null and d.day>p.included_until) then null
        else coalesce(v.visit_count,0) end as visits,
      (select coalesce(sum(v2.visit_count),0) from private.visit_archive_daily v2 where v2.participant_no=p.participant_no
        and v2.visit_date between p.included_from and least(d.day,coalesce(p.included_until,d.day))) as cumulative
    from people p cross join days d left join private.visit_archive_daily v on v.participant_no=p.participant_no and v.visit_date=d.day
  ), before_days as (
    select d::date as day from generate_series(started,coalesce(actual_expansion-1,last_day),interval '1 day') d
  ), before_counts as (
    select d.day as visit_date,coalesce(sum(v.visit_count),0) as visits
    from before_days d left join people p on p.cohort=1 and p.included_from<=d.day
      and (p.included_until is null or p.included_until>=d.day)
    left join private.visit_archive_daily v on v.participant_no=p.participant_no and v.visit_date=d.day group by d.day
  ), compare_days as (
    select d::date as day from generate_series(started,last_day,interval '1 day') d
  ), compare_counts as (
    select d.day,coalesce(sum(v.visit_count),0)::numeric as visits
    from compare_days d left join people p on p.cohort=1 and p.included_from<=d.day
    left join private.visit_archive_daily v on v.participant_no=p.participant_no and v.visit_date=d.day
      and (p.included_until is null or p.included_until>=d.day) group by d.day
  )
  select jsonb_build_object(
    'today',last_day+1,'archived_through',last_day,'baseline_start',started,'baseline_end',coalesce(actual_expansion-1,last_day),'expansion_date',expansion,'actual_expansion_date',actual_expansion,
    'members',coalesce((select jsonb_agg(jsonb_build_object('key',participant_key,'name',display_name,'cohort',cohort,'joined',included_from,'until',included_until) order by participant_no) from people),'[]'::jsonb),
    'daily',coalesce((select jsonb_agg(to_jsonb(c) order by visit_date) from (
      select d.visit_date,
        coalesce(sum(d.visits) filter(where p.cohort=1),0) as baseline_daily_visits,
        coalesce(sum(d.visits),0) as total_daily_visits,
        coalesce(sum(d.cumulative) filter(where p.cohort=1),0) as baseline_cumulative_visits,
        coalesce(sum(d.cumulative),0) as total_cumulative_visits,
        count(*) filter(where p.cohort=1 and d.visits>0) as baseline_active,
        count(*) filter(where d.visits>0) as total_active,
        count(*) filter(where p.cohort=1 and d.visits is not null) as baseline_participants,
        count(*) filter(where d.visits is not null) as total_participants
      from per_person d join people p using(participant_key) group by d.visit_date
    ) c),'[]'::jsonb),
    'people_daily',coalesce((select jsonb_agg(to_jsonb(p) order by visit_date,participant_key) from per_person p),'[]'::jsonb),
    'baseline_period',coalesce((select jsonb_agg(to_jsonb(b) order by visit_date) from before_counts b),'[]'::jsonb),
    'comparison',(select jsonb_build_object(
      'before_days',count(*) filter(where actual_expansion is null or day<actual_expansion),'after_days',count(*) filter(where day>=actual_expansion),
      'before_average',avg(visits) filter(where actual_expansion is null or day<actual_expansion),'after_average',avg(visits) filter(where day>=actual_expansion)
    ) from compare_counts)
  ) into result;
  return result;
end;
$function$;

-- create or replace는 기존 권한을 유지한다. 그래도 명시해 둔다.
revoke all on function private.read_visit_experiment(integer) from public, anon;
grant execute on function private.read_visit_experiment(integer) to authenticated;

-- 되돌리기 (필요할 때만, 직접 실행):
--   1) private.read_visit_experiment를 backend/schema.sql 또는 이 파일 적용 전 정의로 다시 만든다
--      (원본 daily_visits·visit_participants·members를 읽던 버전).
--   2) 보관표가 더 필요 없으면:
--      drop table private.visit_archive_daily, private.visit_archive_participants, private.visit_archive_meta;
--   주의: 수강생 계정을 지운 뒤에는 원본 기록이 없으므로 1)로 돌리면 통계가 비어 보인다.
