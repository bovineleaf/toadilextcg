-- CardShelf: tablas, reglas de seguridad, notificaciones y binders públicos.
-- Pégalo ENTERO en Supabase > SQL Editor > Run. Se puede ejecutar varias veces sin problema.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text,
  photo text,
  public boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists public.snapshots (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.follows (
  follower uuid not null references public.profiles(id) on delete cascade,
  followee uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower, followee),
  check (follower <> followee)
);
create index if not exists follows_followee_idx on public.follows(followee);

create table if not exists public.backups (
  user_id uuid primary key references auth.users(id) on delete cascade,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

-- Binders publicados (para Explorar y para los likes)
create table if not exists public.binders_pub (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references public.profiles(id) on delete cascade,
  key text not null,
  name text not null,
  cols int not null,
  rows int not null,
  pages int not null,
  data jsonb not null,
  cards text not null default '',
  tags text not null default '',
  description text not null default '',
  owner_photo text,
  owner_username text,
  owner_name text,
  likes int not null default 0,
  updated_at timestamptz not null default now(),
  unique (owner, key)
);
alter table public.binders_pub add column if not exists description text not null default '';
alter table public.binders_pub add column if not exists owner_photo text;
create index if not exists binders_pub_likes_idx on public.binders_pub(likes desc, updated_at desc);
create index if not exists binders_pub_new_idx on public.binders_pub(updated_at desc);

create table if not exists public.binder_likes (
  binder_id uuid not null references public.binders_pub(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (binder_id, user_id)
);

-- Campanita: avisos personales (los crean los triggers, no el navegador)
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('follow','like')),
  actor uuid references public.profiles(id) on delete cascade,
  ref text,
  created_at timestamptz not null default now(),
  read boolean not null default false
);
create unique index if not exists notifications_uniq on public.notifications(user_id, kind, actor, coalesce(ref, ''));
create index if not exists notifications_user_idx on public.notifications(user_id, created_at desc);

-- Anuncios de la web: los añades tú desde Table Editor > announcements
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text,
  created_at timestamptz not null default now()
);

alter table public.profiles      enable row level security;
alter table public.snapshots     enable row level security;
alter table public.follows       enable row level security;
alter table public.backups       enable row level security;
alter table public.binders_pub   enable row level security;
alter table public.binder_likes  enable row level security;
alter table public.notifications enable row level security;
alter table public.announcements enable row level security;

-- Perfiles
drop policy if exists "perfiles visibles" on public.profiles;
drop policy if exists "crear mi perfil" on public.profiles;
drop policy if exists "editar mi perfil" on public.profiles;
drop policy if exists "borrar mi perfil" on public.profiles;
create policy "perfiles visibles" on public.profiles for select using (true);
create policy "crear mi perfil"   on public.profiles for insert with check (id = auth.uid());
create policy "editar mi perfil"  on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy "borrar mi perfil"  on public.profiles for delete using (id = auth.uid());

-- Colección publicada
drop policy if exists "ver colecciones publicas" on public.snapshots;
drop policy if exists "publicar la mia" on public.snapshots;
drop policy if exists "actualizar la mia" on public.snapshots;
drop policy if exists "borrar la mia" on public.snapshots;
create policy "ver colecciones publicas" on public.snapshots for select
  using (user_id = auth.uid() or exists (select 1 from public.profiles p where p.id = user_id and p.public));
create policy "publicar la mia"   on public.snapshots for insert with check (user_id = auth.uid());
create policy "actualizar la mia" on public.snapshots for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "borrar la mia"     on public.snapshots for delete using (user_id = auth.uid());

-- Seguir
drop policy if exists "ver follows" on public.follows;
drop policy if exists "seguir" on public.follows;
drop policy if exists "dejar de seguir" on public.follows;
create policy "ver follows"     on public.follows for select using (true);
create policy "seguir"          on public.follows for insert with check (follower = auth.uid());
create policy "dejar de seguir" on public.follows for delete using (follower = auth.uid() or followee = auth.uid());

-- Copia privada
drop policy if exists "mi copia" on public.backups;
create policy "mi copia" on public.backups for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Binders públicos: los ve cualquiera, solo el dueño los gestiona
drop policy if exists "ver binders" on public.binders_pub;
drop policy if exists "publicar binder" on public.binders_pub;
drop policy if exists "editar mi binder" on public.binders_pub;
drop policy if exists "borrar mi binder" on public.binders_pub;
create policy "ver binders"      on public.binders_pub for select using (true);
create policy "publicar binder"  on public.binders_pub for insert with check (owner = auth.uid());
create policy "editar mi binder" on public.binders_pub for update using (owner = auth.uid()) with check (owner = auth.uid());
create policy "borrar mi binder" on public.binders_pub for delete using (owner = auth.uid());

-- Likes: cada persona gestiona los suyos
drop policy if exists "ver mis likes" on public.binder_likes;
drop policy if exists "dar like" on public.binder_likes;
drop policy if exists "quitar like" on public.binder_likes;
create policy "ver mis likes" on public.binder_likes for select using (user_id = auth.uid());
create policy "dar like"      on public.binder_likes for insert with check (user_id = auth.uid());
create policy "quitar like"   on public.binder_likes for delete using (user_id = auth.uid());

-- Notificaciones: cada persona ve y marca las suyas
drop policy if exists "ver mis avisos" on public.notifications;
drop policy if exists "marcar mis avisos" on public.notifications;
drop policy if exists "borrar mis avisos" on public.notifications;
create policy "ver mis avisos"    on public.notifications for select using (user_id = auth.uid());
create policy "marcar mis avisos" on public.notifications for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "borrar mis avisos" on public.notifications for delete using (user_id = auth.uid());

-- Anuncios: los lee cualquiera
drop policy if exists "ver anuncios" on public.announcements;
create policy "ver anuncios" on public.announcements for select using (true);

-- Triggers (se ejecutan con permisos de sistema para que nadie pueda falsear avisos ni likes)
create or replace function public.tg_follow_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications(user_id, kind, actor) values (new.followee, 'follow', new.follower) on conflict do nothing;
  return new;
end $$;
drop trigger if exists follow_notify on public.follows;
create trigger follow_notify after insert on public.follows for each row execute function public.tg_follow_notify();

create or replace function public.tg_like_count() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    update public.binders_pub set likes = likes + 1 where id = new.binder_id;
    insert into public.notifications(user_id, kind, actor, ref)
      select owner, 'like', new.user_id, new.binder_id::text from public.binders_pub
      where id = new.binder_id and owner <> new.user_id on conflict do nothing;
    return new;
  else
    update public.binders_pub set likes = greatest(likes - 1, 0) where id = old.binder_id;
    return old;
  end if;
end $$;
drop trigger if exists like_count on public.binder_likes;
create trigger like_count after insert or delete on public.binder_likes for each row execute function public.tg_like_count();

-- Permisos
grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.snapshots, public.follows, public.binders_pub, public.announcements to anon, authenticated;
grant insert, update, delete on public.profiles, public.snapshots to authenticated;
grant insert, delete on public.follows to authenticated;
grant all on public.backups to authenticated;
-- binders_pub: nadie puede tocar la columna likes desde el navegador
revoke insert, update on public.binders_pub from authenticated;
grant insert (owner, key, name, cols, rows, pages, data, cards, tags, description, owner_photo, owner_username, owner_name, updated_at) on public.binders_pub to authenticated;
grant update (name, cols, rows, pages, data, cards, tags, description, owner_photo, owner_username, owner_name, updated_at) on public.binders_pub to authenticated;
grant delete on public.binders_pub to authenticated;
grant select, insert, delete on public.binder_likes to authenticated;
grant select, delete on public.notifications to authenticated;
grant update (read) on public.notifications to authenticated;
