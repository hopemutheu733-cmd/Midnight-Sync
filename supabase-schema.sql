create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.room_members (
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

create table if not exists public.shared_state (
  room_id uuid primary key references public.rooms(id) on delete cascade,
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  updated_at timestamptz not null default now()
);

create table if not exists public.room_invites (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  used_by uuid,
  expires_at timestamptz not null default now() + interval '7 days',
  created_at timestamptz not null default now()
);

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
alter table public.shared_state enable row level security;
alter table public.room_invites enable row level security;

drop policy if exists "room members can read their rooms" on public.rooms;
create policy "room members can read their rooms"
  on public.rooms for select to authenticated
  using (exists (
    select 1 from public.room_members m
    where m.room_id = rooms.id and m.user_id = (select auth.uid())
  ));

drop policy if exists "users can read their own memberships" on public.room_members;
create policy "users can read their own memberships"
  on public.room_members for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "room members can read shared state" on public.shared_state;
create policy "room members can read shared state"
  on public.shared_state for select to authenticated
  using (exists (
    select 1 from public.room_members m
    where m.room_id = shared_state.room_id and m.user_id = (select auth.uid())
  ));

drop policy if exists "room members can create shared state" on public.shared_state;
create policy "room members can create shared state"
  on public.shared_state for insert to authenticated
  with check (exists (
    select 1 from public.room_members m
    where m.room_id = shared_state.room_id and m.user_id = (select auth.uid())
  ));

drop policy if exists "room members can update shared state" on public.shared_state;
create policy "room members can update shared state"
  on public.shared_state for update to authenticated
  using (exists (
    select 1 from public.room_members m
    where m.room_id = shared_state.room_id and m.user_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.room_members m
    where m.room_id = shared_state.room_id and m.user_id = (select auth.uid())
  ));

grant select on public.rooms, public.room_members, public.shared_state to authenticated;
grant insert, update on public.shared_state to authenticated;
grant usage on schema public to authenticated;

create or replace function public.create_shared_room(initial_payload jsonb)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  new_room_id uuid;
  current_user_id uuid := auth.uid();
begin
  if current_user_id is null then
    raise exception 'Sign in before creating a shared room.';
  end if;
  if initial_payload is null or jsonb_typeof(initial_payload) <> 'object' then
    raise exception 'Initial room data must be a JSON object.';
  end if;

  insert into public.rooms (owner_id)
  values (current_user_id)
  returning id into new_room_id;

  insert into public.room_members (room_id, user_id)
  values (new_room_id, current_user_id);

  insert into public.shared_state (room_id, payload)
  values (new_room_id, initial_payload);

  return new_room_id;
end;
$$;

create or replace function public.create_shared_invite(target_room uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  invite_code uuid;
  current_user_id uuid := auth.uid();
begin
  if current_user_id is null or not exists (
    select 1 from public.room_members
    where room_id = target_room and user_id = current_user_id
  ) then
    raise exception 'Only a signed-in room member can create an invite.';
  end if;
  if (select count(*) from public.room_members where room_id = target_room) >= 2 then
    raise exception 'This room already has two members.';
  end if;

  insert into public.room_invites (room_id, created_by)
  values (target_room, current_user_id)
  returning id into invite_code;

  return invite_code;
end;
$$;

create or replace function public.join_shared_room(invite_code uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  invite_row public.room_invites%rowtype;
  current_user_id uuid := auth.uid();
begin
  if current_user_id is null then
    raise exception 'Sign in before joining a shared room.';
  end if;

  select * into invite_row
  from public.room_invites
  where id = invite_code and expires_at > now() and used_by is null
  for update;

  if not found then
    raise exception 'That invite is invalid, expired, or already used.';
  end if;
  perform 1 from public.rooms where id = invite_row.room_id for update;
  if exists (
    select 1 from public.room_members
    where room_id = invite_row.room_id and user_id = current_user_id
  ) then
    raise exception 'You are already a member of this room.';
  end if;
  if (select count(*) from public.room_members where room_id = invite_row.room_id) >= 2 then
    raise exception 'This room already has two members.';
  end if;

  insert into public.room_members (room_id, user_id)
  values (invite_row.room_id, current_user_id);

  update public.room_invites
  set used_by = current_user_id
  where id = invite_row.id;

  return invite_row.room_id;
end;
$$;

revoke all on function public.create_shared_room(jsonb) from public;
revoke all on function public.create_shared_invite(uuid) from public;
revoke all on function public.join_shared_room(uuid) from public;
grant execute on function public.create_shared_room(jsonb) to authenticated;
grant execute on function public.create_shared_invite(uuid) to authenticated;
grant execute on function public.join_shared_room(uuid) to authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'shared_state'
  ) then
    alter publication supabase_realtime add table public.shared_state;
  end if;
end;
$$;
