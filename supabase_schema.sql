-- GymPilot updated schema. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.gyms (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 2 and 100),
  registration_token uuid not null default gen_random_uuid() unique,
  created_at timestamptz not null default now()
);
alter table public.gyms add column if not exists registration_token uuid default gen_random_uuid();
update public.gyms set registration_token=gen_random_uuid() where registration_token is null;
alter table public.gyms alter column registration_token set not null;
create unique index if not exists gyms_registration_token_idx on public.gyms(registration_token);

create table if not exists public.members (
  id uuid primary key default gen_random_uuid(), gym_id uuid not null references public.gyms(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 100),
  phone text not null check (char_length(phone) between 8 and 20),
  plan text not null default 'Monthly' check (plan in ('Monthly','Quarterly','Yearly')),
  paid boolean not null default false, expiry_date date, created_at timestamptz not null default now()
);
create index if not exists members_gym_id_created_at_idx on public.members(gym_id, created_at desc);

create table if not exists public.member_requests (
  id uuid primary key default gen_random_uuid(), gym_id uuid not null references public.gyms(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 100),
  phone text not null check (char_length(phone) between 8 and 20),
  age integer check (age is null or age between 13 and 100), address text,
  plan text not null default 'Monthly' check (plan in ('Monthly','Quarterly','Yearly')),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);
create index if not exists member_requests_gym_status_idx on public.member_requests(gym_id,status,created_at desc);

create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(), gym_id uuid not null references public.gyms(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete cascade,
  attendance_date date not null default current_date,
  status text not null check (status in ('present','absent')),
  created_at timestamptz not null default now(), unique(member_id,attendance_date)
);

alter table public.gyms enable row level security;
alter table public.members enable row level security;
alter table public.member_requests enable row level security;
alter table public.attendance enable row level security;

drop policy if exists "owners read own gym" on public.gyms;
create policy "owners read own gym" on public.gyms for select to authenticated using(owner_id=(select auth.uid()));
drop policy if exists "owners create own gym" on public.gyms;
create policy "owners create own gym" on public.gyms for insert to authenticated with check(owner_id=(select auth.uid()));
drop policy if exists "owners update own gym" on public.gyms;
create policy "owners update own gym" on public.gyms for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
drop policy if exists "owners delete own gym" on public.gyms;
create policy "owners delete own gym" on public.gyms for delete to authenticated using(owner_id=(select auth.uid()));

drop policy if exists "gym owners read own members" on public.members;
create policy "gym owners read own members" on public.members for select to authenticated using(exists(select 1 from public.gyms g where g.id=members.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "gym owners add own members" on public.members;
create policy "gym owners add own members" on public.members for insert to authenticated with check(exists(select 1 from public.gyms g where g.id=members.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "gym owners update own members" on public.members;
create policy "gym owners update own members" on public.members for update to authenticated using(exists(select 1 from public.gyms g where g.id=members.gym_id and g.owner_id=(select auth.uid()))) with check(exists(select 1 from public.gyms g where g.id=members.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "gym owners delete own members" on public.members;
create policy "gym owners delete own members" on public.members for delete to authenticated using(exists(select 1 from public.gyms g where g.id=members.gym_id and g.owner_id=(select auth.uid())));

drop policy if exists "owners read own registration requests" on public.member_requests;
create policy "owners read own registration requests" on public.member_requests for select to authenticated using(exists(select 1 from public.gyms g where g.id=member_requests.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "owners update own registration requests" on public.member_requests;
create policy "owners update own registration requests" on public.member_requests for update to authenticated using(exists(select 1 from public.gyms g where g.id=member_requests.gym_id and g.owner_id=(select auth.uid())));

drop policy if exists "owners read own attendance" on public.attendance;
create policy "owners read own attendance" on public.attendance for select to authenticated using(exists(select 1 from public.gyms g where g.id=attendance.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "owners add own attendance" on public.attendance;
create policy "owners add own attendance" on public.attendance for insert to authenticated with check(exists(select 1 from public.gyms g where g.id=attendance.gym_id and g.owner_id=(select auth.uid())));
drop policy if exists "owners update own attendance" on public.attendance;
create policy "owners update own attendance" on public.attendance for update to authenticated using(exists(select 1 from public.gyms g where g.id=attendance.gym_id and g.owner_id=(select auth.uid()))) with check(exists(select 1 from public.gyms g where g.id=attendance.gym_id and g.owner_id=(select auth.uid())));

create or replace function public.approve_member_request(request_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare req public.member_requests; owner uuid;
begin
  select * into req from public.member_requests where id=request_id for update;
  if not found then raise exception 'Request not found'; end if;
  select owner_id into owner from public.gyms where id=req.gym_id;
  if owner is distinct from auth.uid() then raise exception 'Not authorized'; end if;
  if req.status <> 'pending' then raise exception 'Request is no longer pending'; end if;
  insert into public.members(gym_id,name,phone,plan,paid) values(req.gym_id,req.name,req.phone,req.plan,false);
  update public.member_requests set status='approved' where id=request_id;
end; $$;
revoke all on function public.approve_member_request(uuid) from public;
grant execute on function public.approve_member_request(uuid) to authenticated;

create or replace function public.reject_member_request(request_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare req public.member_requests; owner uuid;
begin
  select * into req from public.member_requests where id=request_id for update;
  if not found then raise exception 'Request not found'; end if;
  select owner_id into owner from public.gyms where id=req.gym_id;
  if owner is distinct from auth.uid() then raise exception 'Not authorized'; end if;
  update public.member_requests set status='rejected' where id=request_id and status='pending';
end; $$;
revoke all on function public.reject_member_request(uuid) from public;
grant execute on function public.reject_member_request(uuid) to authenticated;
