-- ICM Aragoiânia: schema and row-level security
-- Run once in the Supabase SQL Editor before configuring the website.
create extension if not exists pgcrypto;
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create table if not exists public.assistance_groups(
 id uuid primary key default gen_random_uuid(), name text not null unique, responsible_name text not null
);
create table if not exists public.church_groups(
 id uuid primary key default gen_random_uuid(), name text not null unique, description text not null default ''
);
create table if not exists public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null,
 role text not null check(role in ('administrator','pastor','deacon','assistance_manager','group_manager','member')),
 assistance_group_id uuid references public.assistance_groups(id),
 church_group_id uuid references public.church_groups(id),
 created_at timestamptz not null default now(),
 check(role <> 'assistance_manager' or assistance_group_id is not null),
 check(role <> 'group_manager' or church_group_id is not null)
);
create table if not exists public.members(
 id uuid primary key default gen_random_uuid(), full_name text not null,
 status text not null, category text not null, sex text check(sex is null or sex in ('F','M')),
 assistance_group_id uuid not null references public.assistance_groups(id),
 assisted_by_member_id uuid references public.members(id) on delete set null,
 created_by uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.members add column if not exists assisted_by_member_id uuid references public.members(id) on delete set null;
create table if not exists public.member_group_links(
 member_id uuid not null references public.members(id) on delete cascade,
 group_id uuid not null references public.church_groups(id) on delete cascade,
 function_name text not null default '',
 primary key(member_id,group_id,function_name)
);
create table if not exists public.member_functions(
 member_id uuid not null references public.members(id) on delete cascade,
 function_name text not null,
 primary key(member_id,function_name)
);
create table if not exists public.scales(
 id uuid primary key default gen_random_uuid(), group_id uuid not null references public.church_groups(id),
 service_date date not null, slot text not null, person_name text not null, notes text,
 created_by uuid not null default auth.uid() references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists public.attendance(
 id uuid primary key default gen_random_uuid(), event_date date not null,
 event_name text not null check(event_name in ('Culto','Reunião','Evento extraordinário')),
 present_count integer not null check(present_count>=0), expected_count integer not null check(expected_count>0 and present_count<=expected_count), notes text,
 created_by uuid not null default auth.uid() references auth.users(id), created_at timestamptz not null default now(),
 check(extract(dow from event_date) <> 5 or event_name='Evento extraordinário')
);
create table if not exists public.occurrences(
 id uuid primary key default gen_random_uuid(), incident_date date not null, event_name text not null,
 affected_group text not null, category text not null, description text not null,
 status text not null default 'Aberta' check(status in ('Aberta','Em acompanhamento','Encerrada')),
 reporter_id uuid not null default auth.uid() references auth.users(id),
 created_at timestamptz not null default now(), reviewed_by uuid references auth.users(id), reviewed_at timestamptz, decision_notes text
);
create table if not exists public.ministry_actions(
 id uuid primary key default gen_random_uuid(), action_type text not null,
 title text not null, church_group_id uuid references public.church_groups(id),
 assistance_group_id uuid references public.assistance_groups(id), scheduled_at timestamptz not null,
 responsible_name text not null, notes text,
 status text not null default 'planned' check(status in ('planned','confirmed','completed','cancelled')),
 created_by uuid not null default auth.uid() references auth.users(id), created_at timestamptz not null default now(),
 check(church_group_id is null or assistance_group_id is null)
);
create table if not exists public.attachments(
 id uuid primary key default gen_random_uuid(), action_id uuid not null references public.ministry_actions(id) on delete cascade,
 file_name text not null, storage_path text not null unique, mime_type text not null,
 uploaded_by uuid not null default auth.uid() references auth.users(id), created_at timestamptz not null default now()
);

insert into public.assistance_groups(id,name,responsible_name) values
 ('a0000000-0000-4000-8000-000000000001','Grupo A',''),
 ('a0000000-0000-4000-8000-000000000002','Grupo B','') on conflict(name) do update set responsible_name=excluded.responsible_name;
insert into public.church_groups(name,description) values
 ('Obreiros','Escala da porta e à frente no púlpito'),('Ensino e cuidado','Professoras e grupo de intercessão'),
 ('Louvor','Escala de louvor'),('Instrumentistas','Escala de instrumentistas'),('Projeção','Apoio de projeção'),
 ('Operação de som','Apoio de som'),('Oração','Grupo de oração'),('Limpeza','Organização e limpeza'),
 ('Acessibilidade','Apoio de acessibilidade'),('Trabalho social','Ações de apoio social') on conflict(name) do nothing;

create or replace function private.current_role() returns text language sql stable security definer set search_path=''
as $$ select p.role from public.profiles p where p.id=(select auth.uid()) $$;
create or replace function private.current_assistance_group() returns uuid language sql stable security definer set search_path=''
as $$ select p.assistance_group_id from public.profiles p where p.id=(select auth.uid()) $$;
create or replace function private.current_church_group() returns uuid language sql stable security definer set search_path=''
as $$ select p.church_group_id from public.profiles p where p.id=(select auth.uid()) $$;
create or replace function private.can_view_member(target_member uuid) returns boolean language sql stable security definer set search_path=''
as $$ select case when private.current_role() in ('administrator','pastor','deacon') then true
 when private.current_role()='assistance_manager' then exists(select 1 from public.members m where m.id=target_member and m.assistance_group_id=private.current_assistance_group())
 when private.current_role()='group_manager' then exists(select 1 from public.members m where m.id=target_member and m.created_by=(select auth.uid())) or exists(select 1 from public.member_group_links l where l.member_id=target_member and l.group_id=private.current_church_group()) else false end $$;
create or replace function private.can_access_action(target_action uuid) returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from public.ministry_actions a where a.id=target_action and (
 private.current_role() in ('administrator','pastor','deacon') or a.created_by=(select auth.uid()) or
 (private.current_role()='group_manager' and a.church_group_id=private.current_church_group()) or
 (private.current_role()='assistance_manager' and a.assistance_group_id=private.current_assistance_group()))) $$;
create or replace function private.can_manage_action(target_action uuid) returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from public.ministry_actions a where a.id=target_action and (
 private.current_role() in ('administrator','pastor','deacon') or
 (private.current_role()='group_manager' and a.church_group_id=private.current_church_group()) or
 (private.current_role()='assistance_manager' and a.assistance_group_id=private.current_assistance_group()))) $$;
create or replace function private.uuid_from_path(path_part text) returns uuid language plpgsql immutable set search_path=''
as $$ begin return path_part::uuid; exception when others then return null; end $$;
revoke all on all functions in schema private from public,anon;
grant execute on all functions in schema private to authenticated;

alter table public.assistance_groups enable row level security;
alter table public.church_groups enable row level security;
alter table public.profiles enable row level security;
alter table public.members enable row level security;
alter table public.member_group_links enable row level security;
alter table public.member_functions enable row level security;
revoke all on public.member_functions from anon,authenticated;
grant select on public.member_functions to authenticated;
alter table public.scales enable row level security;
alter table public.attendance enable row level security;
alter table public.occurrences enable row level security;
alter table public.ministry_actions enable row level security;
alter table public.attachments enable row level security;
revoke all on public.assistance_groups,public.church_groups,public.profiles,public.members,public.member_group_links,public.scales,public.attendance,public.occurrences,public.ministry_actions,public.attachments from anon,authenticated;
grant select on public.assistance_groups,public.church_groups to authenticated;
grant select on public.profiles to authenticated;
grant select,insert,update,delete on public.members,public.member_group_links,public.scales,public.attendance,public.occurrences,public.ministry_actions,public.attachments to authenticated;

create policy assistance_groups_read on public.assistance_groups for select to authenticated using(true);
create policy church_groups_read on public.church_groups for select to authenticated using(true);
create policy church_groups_admin on public.church_groups for all to authenticated using(private.current_role()='administrator') with check(private.current_role()='administrator');
create policy profiles_self_or_ministry on public.profiles for select to authenticated using(id=(select auth.uid()) or private.current_role() in ('administrator','pastor','deacon'));
create policy profiles_admin_update on public.profiles for update to authenticated using(private.current_role()='administrator') with check(private.current_role()='administrator');
create policy members_read_scope on public.members for select to authenticated using(private.can_view_member(id));
create policy member_functions_read on public.member_functions for select to authenticated using(private.can_view_member(member_id));
create policy members_insert_scope on public.members for insert to authenticated with check(created_by=(select auth.uid()) and (private.current_role() in ('administrator','pastor','deacon','group_manager') or (private.current_role()='assistance_manager' and assistance_group_id=private.current_assistance_group())));
create policy members_update_scope on public.members for update to authenticated using(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='assistance_manager' and assistance_group_id=private.current_assistance_group())) with check(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='assistance_manager' and assistance_group_id=private.current_assistance_group()));
create policy members_delete_admin on public.members for delete to authenticated using(private.current_role()='administrator');
create policy links_read_scope on public.member_group_links for select to authenticated using(private.can_view_member(member_id));
create policy links_insert_scope on public.member_group_links for insert to authenticated with check(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group()));
create policy links_update_scope on public.member_group_links for update to authenticated using(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group())) with check(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group()));
create policy links_delete_scope on public.member_group_links for delete to authenticated using(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group()));
create policy scales_read_scope on public.scales for select to authenticated using(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group()));
create policy scales_insert_scope on public.scales for insert to authenticated with check(created_by=(select auth.uid()) and (private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group())));
create policy scales_update_scope on public.scales for update to authenticated using(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group())) with check(private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and group_id=private.current_church_group()));
create policy scales_delete_scope on public.scales for delete to authenticated using(private.current_role() in ('administrator','pastor','deacon'));
create policy attendance_read_scope on public.attendance for select to authenticated using(private.current_role() in ('administrator','pastor','deacon'));
create policy attendance_insert_scope on public.attendance for insert to authenticated with check(created_by=(select auth.uid()) and private.current_role() in ('administrator','pastor','deacon','group_manager'));
create policy attendance_update_scope on public.attendance for update to authenticated using(private.current_role() in ('administrator','pastor','deacon')) with check(private.current_role() in ('administrator','pastor','deacon'));
create policy occurrences_submit on public.occurrences for insert to authenticated with check(reporter_id=(select auth.uid()));
create policy occurrences_ministry_read on public.occurrences for select to authenticated using(private.current_role() in ('administrator','pastor','deacon'));
create policy occurrences_ministry_update on public.occurrences for update to authenticated using(private.current_role() in ('administrator','pastor','deacon')) with check(private.current_role() in ('administrator','pastor','deacon'));
create policy actions_read_scope on public.ministry_actions for select to authenticated using(private.can_access_action(id));
create policy actions_insert_scope on public.ministry_actions for insert to authenticated with check(created_by=(select auth.uid()) and (private.current_role() in ('administrator','pastor','deacon') or (private.current_role()='group_manager' and church_group_id=private.current_church_group()) or (private.current_role()='assistance_manager' and assistance_group_id=private.current_assistance_group())));
create policy actions_update_scope on public.ministry_actions for update to authenticated using(private.can_manage_action(id)) with check(private.can_manage_action(id));
create policy actions_delete_admin on public.ministry_actions for delete to authenticated using(private.current_role()='administrator');
create policy attachments_read_scope on public.attachments for select to authenticated using(private.can_access_action(action_id));
create policy attachments_insert_scope on public.attachments for insert to authenticated with check(uploaded_by=(select auth.uid()) and private.can_manage_action(action_id));
create policy attachments_delete_scope on public.attachments for delete to authenticated using(private.can_manage_action(action_id));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('ministerial-media','ministerial-media',false,52428800,array['image/jpeg','image/png','image/webp','video/mp4','video/webm']) on conflict(id) do update set public=false,file_size_limit=52428800;
create policy ministerial_media_read on storage.objects for select to authenticated using(bucket_id='ministerial-media' and private.can_access_action(private.uuid_from_path((storage.foldername(name))[1])));
create policy ministerial_media_upload on storage.objects for insert to authenticated with check(bucket_id='ministerial-media' and private.can_manage_action(private.uuid_from_path((storage.foldername(name))[1])));
create policy ministerial_media_delete on storage.objects for delete to authenticated using(bucket_id='ministerial-media' and private.can_manage_action(private.uuid_from_path((storage.foldername(name))[1])));

