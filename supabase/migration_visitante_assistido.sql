alter table public.members
  add column if not exists sex text check (sex is null or sex in ('F','M'));
alter table public.members
  add column if not exists assisted_by_member_id uuid references public.members(id) on delete set null;

create table if not exists public.member_functions(
  member_id uuid not null references public.members(id) on delete cascade,
  function_name text not null,
  primary key(member_id, function_name)
);
alter table public.member_functions enable row level security;
drop policy if exists member_functions_read on public.member_functions;
create policy member_functions_read on public.member_functions
  for select to authenticated using (private.can_view_member(member_id));

revoke all on public.member_functions from anon,authenticated;
grant select on public.member_functions to authenticated;

