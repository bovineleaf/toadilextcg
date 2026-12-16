-- toadilextcg: tablas, reglas de seguridad, notificaciones y binders públicos.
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

-- =====================================================================
-- v3: enlaces públicos, comentarios, avisos nuevos, panel de administración
-- (se puede ejecutar todo de nuevo sin problema)
-- =====================================================================

-- Tipos de aviso nuevos + texto informativo
alter table public.notifications add column if not exists info text;
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('follow','like','comment','copy','event'));
-- Solo evitamos duplicados en avisos que deben salir una vez
drop index if exists public.notifications_uniq;
create unique index if not exists notifications_uniq2 on public.notifications(user_id, kind, actor, coalesce(ref, ''))
  where kind in ('follow','like','copy','event');

-- Administradores (tú): añade tu usuario con el SQL de más abajo
create table if not exists public.admins (
  user_id uuid primary key references public.profiles(id) on delete cascade
);
alter table public.admins enable row level security;
drop policy if exists "ver si soy admin" on public.admins;
create policy "ver si soy admin" on public.admins for select using (user_id = auth.uid());
grant select on public.admins to authenticated;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid())
$$;
grant execute on function public.is_admin() to anon, authenticated;

-- Anuncios: solo los administradores los crean y borran
drop policy if exists "admin crea anuncios" on public.announcements;
drop policy if exists "admin borra anuncios" on public.announcements;
create policy "admin crea anuncios" on public.announcements for insert with check (public.is_admin());
create policy "admin borra anuncios" on public.announcements for delete using (public.is_admin());
grant insert, delete on public.announcements to authenticated;

-- Comentarios en binders públicos
create table if not exists public.binder_comments (
  id uuid primary key default gen_random_uuid(),
  binder_id uuid not null references public.binders_pub(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  username text,
  body text not null check (char_length(body) between 1 and 300 and body !~* 'https?://|www\.'),
  reports int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists binder_comments_idx on public.binder_comments(binder_id, created_at desc);
create table if not exists public.comment_reports (
  comment_id uuid not null references public.binder_comments(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason text,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);
create table if not exists public.binder_copies (
  binder_id uuid not null references public.binders_pub(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (binder_id, user_id)
);
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  ref text not null,
  info text,
  created_at timestamptz not null default now(),
  unique (user_id, ref)
);
alter table public.binder_comments enable row level security;
alter table public.comment_reports enable row level security;
alter table public.binder_copies   enable row level security;
alter table public.events          enable row level security;

drop policy if exists "ver comentarios" on public.binder_comments;
drop policy if exists "admin ve comentarios" on public.binder_comments;
drop policy if exists "comentar" on public.binder_comments;
drop policy if exists "borrar comentario" on public.binder_comments;
drop policy if exists "admin modera" on public.binder_comments;
create policy "ver comentarios" on public.binder_comments for select using (reports < 3);
create policy "admin ve comentarios" on public.binder_comments for select using (public.is_admin());
create policy "comentar" on public.binder_comments for insert with check (user_id = auth.uid());
create policy "borrar comentario" on public.binder_comments for delete using (
  user_id = auth.uid() or public.is_admin()
  or exists (select 1 from public.binders_pub b where b.id = binder_id and b.owner = auth.uid()));
create policy "admin modera" on public.binder_comments for update using (public.is_admin()) with check (public.is_admin());

drop policy if exists "denunciar" on public.comment_reports;
drop policy if exists "admin ve denuncias" on public.comment_reports;
create policy "denunciar" on public.comment_reports for insert with check (user_id = auth.uid());
create policy "admin ve denuncias" on public.comment_reports for select using (public.is_admin());

drop policy if exists "copiar binder" on public.binder_copies;
create policy "copiar binder" on public.binder_copies for insert with check (user_id = auth.uid());

drop policy if exists "crear evento" on public.events;
create policy "crear evento" on public.events for insert with check (user_id = auth.uid());

grant select on public.binder_comments to anon, authenticated;
grant insert (binder_id, username, body) on public.binder_comments to authenticated;
grant update (reports) on public.binder_comments to authenticated;
grant delete on public.binder_comments to authenticated;
grant select, insert on public.comment_reports to authenticated;
grant insert on public.binder_copies to authenticated;
grant insert (ref, info) on public.events to authenticated;

-- Triggers
create or replace function public.tg_comment_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.binder_comments where user_id = new.user_id and created_at > now() - interval '1 minute') >= 5 then
    raise exception 'Demasiados comentarios seguidos. Espera un minuto.';
  end if;
  return new;
end $$;
drop trigger if exists comment_guard on public.binder_comments;
create trigger comment_guard before insert on public.binder_comments for each row execute function public.tg_comment_guard();

create or replace function public.tg_comment_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications(user_id, kind, actor, ref, info)
    select owner, 'comment', new.user_id, new.binder_id::text, left(new.body, 80) from public.binders_pub
    where id = new.binder_id and owner <> new.user_id;
  return new;
end $$;
drop trigger if exists comment_notify on public.binder_comments;
create trigger comment_notify after insert on public.binder_comments for each row execute function public.tg_comment_notify();

create or replace function public.tg_report_count() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.binder_comments set reports = reports + 1 where id = new.comment_id;
  return new;
end $$;
drop trigger if exists report_count on public.comment_reports;
create trigger report_count after insert on public.comment_reports for each row execute function public.tg_report_count();

create or replace function public.tg_copy_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.notifications(user_id, kind, actor, ref)
    select owner, 'copy', new.user_id, new.binder_id::text from public.binders_pub
    where id = new.binder_id and owner <> new.user_id on conflict do nothing;
  return new;
end $$;
drop trigger if exists copy_notify on public.binder_copies;
create trigger copy_notify after insert on public.binder_copies for each row execute function public.tg_copy_notify();

-- Logros y expansiones completadas: avisan a quien te sigue (solo si tu perfil es público)
create or replace function public.tg_event_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.profiles where id = new.user_id and public) then
    insert into public.notifications(user_id, kind, actor, ref, info)
      select follower, 'event', new.user_id, new.ref, left(new.info, 80) from public.follows where followee = new.user_id
      on conflict do nothing;
  end if;
  return new;
end $$;
drop trigger if exists event_notify on public.events;
create trigger event_notify after insert on public.events for each row execute function public.tg_event_notify();

-- ---------------------------------------------------------------------
-- HAZTE ADMINISTRADOR (cambia tu_usuario por tu nombre de usuario y ejecuta SOLO esta línea):
--   insert into public.admins select id from public.profiles where username = 'tu_usuario' on conflict do nothing;
-- Después, en la web: Cuenta > Panel de administración.
-- ---------------------------------------------------------------------
