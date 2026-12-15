-- visit-archive.sql 적용 후 검증. 바꾸는 것 없이 끝에서 rollback한다.
-- 기대값(2026-12-14 적용 기준): 참여자 23명, 기준 집단 5명, 접속 157회, 마지막 날 2026-12-09.
begin;

-- 1) 보관표 내용
select (select count(*) from private.visit_archive_participants) as people,
       (select count(*) from private.visit_archive_participants where cohort = 1) as cohort1,
       (select sum(visit_count) from private.visit_archive_daily) as visits,
       (select archived_through from private.visit_archive_meta) as archived_through;

-- 2) 일반 역할은 보관표를 직접 읽지 못한다 (false 3개가 나와야 한다)
select has_table_privilege('authenticated', 'private.visit_archive_daily', 'select') as auth_daily,
       has_table_privilege('anon', 'private.visit_archive_participants', 'select') as anon_people,
       has_table_privilege('authenticated', 'private.visit_archive_meta', 'select') as auth_meta;

-- 3) 개발팀 계정으로 관측소 기간별 응답: 일 수 = 기간, 이름은 모두 '참여자 NN'
select set_config('request.jwt.claims',
  json_build_object('sub', (select member_id from private.chat_members limit 1), 'role', 'authenticated')::text, true);
select d as days, jsonb_array_length(r->'daily') as daily, r->>'today' as today,
       (select count(*) from jsonb_array_elements(r->'members') m where m->>'name' !~ '^참여자 [0-9]{2}$') as non_anonymous
from (values (7), (14), (30), (90)) v(d), lateral (select public.get_visit_experiment(d) as r) x;

rollback;
