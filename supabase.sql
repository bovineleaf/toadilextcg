-- CardShelf: tablas y reglas de seguridad. Pégalo entero en Supabase > SQL Editor > Run.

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

alter table public.profiles  enable row level security;
alter table public.snapshots enable row level security;
alter table public.follows   enable row level security;
alter table public.backups   enable row level security;

-- Perfiles: nombre y foto visibles para todos; solo tú editas el tuyo.
create policy "perfiles visibles" on public.profiles for select using (true);
create policy "crear mi perfil"   on public.profiles for insert with check (id = auth.uid());
create policy "editar mi perfil"  on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy "borrar mi perfil"  on public.profiles for delete using (id = auth.uid());

-- Colección publicada: solo si el perfil es público (o es tuya).
create policy "ver colecciones publicas" on public.snapshots for select
  using (user_id = auth.uid() or exists (select 1 from public.profiles p where p.id = user_id and p.public));
create policy "publicar la mia"  on public.snapshots for insert with check (user_id = auth.uid());
create policy "actualizar la mia" on public.snapshots for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "borrar la mia"    on public.snapshots for delete using (user_id = auth.uid());

-- Seguir: la lista de quién sigue a quién es visible; solo tú gestionas a quién sigues.
create policy "ver follows"       on public.follows for select using (true);
create policy "seguir"            on public.follows for insert with check (follower = auth.uid());
create policy "dejar de seguir"   on public.follows for delete using (follower = auth.uid() or followee = auth.uid());

-- Copia de seguridad privada: solo tú.
create policy "mi copia" on public.backups for all using (user_id = auth.uid()) with check (user_id = auth.uid());

grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.snapshots, public.follows to anon, authenticated;
grant insert, update, delete on public.profiles, public.snapshots, public.follows to authenticated;
grant all on public.backups to authenticated;
