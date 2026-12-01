-- 학교 사전 예약 방문제: 방문 신청(visits)과 관리자 명단(staff)
-- Supabase SQL Editor에서 한 번만 실행한다.

-- ① 관리자 명단 (여기에 등록된 계정만 관리자 화면을 쓴다)
create table public.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

-- ② 방문 신청
create table public.visits (
  id bigint generated always as identity primary key,
  visitor_name text not null check (char_length(visitor_name) between 1 and 50),
  purpose text not null check (char_length(purpose) between 1 and 200),
  visit_date date not null,
  visit_time time not null check (visit_time between '08:30' and '16:30'),
  phone text not null check (phone ~ '^01[0-9]-[0-9]{3,4}-[0-9]{4}$'),
  agreed boolean not null check (agreed),
  agreed_at timestamptz not null default now(),
  status text not null default '대기' check (status in ('대기', '승인')),
  created_at timestamptz not null default now(),
  approved_at timestamptz,
  approved_by uuid references auth.users(id),
  checked_in boolean not null default false,
  checked_at timestamptz
);

-- ③ "지금 로그인한 사람이 관리자인가?"를 알려 주는 함수
create function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.staff where user_id = (select auth.uid())
  );
$$;
revoke execute on function public.is_staff() from public, anon;
grant execute on function public.is_staff() to authenticated;

-- ④ 기본 권한을 모두 거두고, 필요한 것만 준다
revoke all on public.visits from anon, authenticated;
revoke all on public.staff  from anon, authenticated;

grant insert on public.visits to anon, authenticated;          -- 누구나 신청
grant select, delete on public.visits to authenticated;         -- 로그인한 사람(아래에서 관리자로 좁힘)
grant update (status, approved_at, approved_by, checked_in, checked_at)
  on public.visits to authenticated;                            -- 승인과 방문 확인 칸만 고칠 수 있음
grant select on public.staff to authenticated;

-- ⑤ 줄 단위 보안(RLS)
alter table public.visits enable row level security;
alter table public.staff  enable row level security;

create policy "누구나 방문을 신청한다" on public.visits
  for insert to anon, authenticated
  with check (
    status = '대기'
    and agreed
    and approved_at is null
    and approved_by is null
    and checked_in = false
    and checked_at is null
    and visit_date >= (now() at time zone 'Asia/Seoul')::date
  );

create policy "관리자만 신청을 본다" on public.visits
  for select to authenticated
  using ((select public.is_staff()));

create policy "관리자만 승인과 방문 확인을 한다" on public.visits
  for update to authenticated
  using ((select public.is_staff()))
  with check ((select public.is_staff()));

create policy "관리자만 신청을 지운다" on public.visits
  for delete to authenticated
  using ((select public.is_staff()));

create policy "관리자는 자기 명단 줄만 본다" on public.staff
  for select to authenticated
  using (user_id = (select auth.uid()));

-- ⑥ 관리자 등록 (Authentication > Users 에서 계정을 만든 뒤, 이메일만 바꿔 실행)
-- insert into public.staff (user_id, name)
-- select id, '관리자' from auth.users where email = 'pine2081@gmail.com';
-- select * from public.staff;