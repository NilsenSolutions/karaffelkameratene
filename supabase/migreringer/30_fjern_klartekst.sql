-- Fjerner gjengkodene og vertskodene i klartekst fra 28_lesbare_koder.sql. Bare hashen er igjen, så ingen kan lese kodene.
-- Kjøres etter 29_bytt_adminkode.sql. Trygt å kjøre flere ganger. Ikke kjør 28 eller 29 på nytt etterpå.
--
-- NOTER KODENE FØRST: klarteksten slettes for godt. Kodene virker som før, og en glemt kode må byttes i stedet for å slås opp.

-- Administrator som setter en vertskode, får beskjed hvis den er lik adminkoden. En vert får ikke vite det.
create or replace function public.gjeng_sett_koder(p_pin text, p_gjeng text, p_gjengkode text default null, p_vertskode text default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare g gjeng; v_id uuid := vert_gjeng(p_pin, p_gjeng); v_kode text := trim(p_gjengkode); v_vert text := trim(p_vertskode);
begin
  select * into g from gjeng where id = v_id;
  if p_gjengkode is not null then
    if length(v_kode) < 4 then raise exception 'Gjengkoden må ha minst 4 tegn'; end if;
    if g.kode_hash is null or g.kode_hash <> crypt(lower(v_kode), g.kode_hash) then
      update gjeng set kode_hash = crypt(lower(v_kode), gen_salt('bf')), tilgang = gen_random_uuid() where id = v_id;
    end if;
  end if;
  if p_vertskode is not null then
    if length(v_vert) < 6 then raise exception 'Vertskoden må ha minst 6 tegn'; end if;
    if er_adminkode(v_vert) and exists (select 1 from vert_okt where token::text = lower(p_pin) and gjeng_id is null) then
      raise exception 'Vertskoden kan ikke være lik adminkoden';
    end if;
    if g.vert_hash is null or g.vert_hash <> crypt(v_vert, g.vert_hash) then
      update gjeng set vert_hash = crypt(v_vert, gen_salt('bf')) where id = v_id;
      delete from vert_okt where gjeng_id = v_id and token::text <> lower(p_pin);
    end if;
  end if;
end $$;

create or replace function public.gjeng_opprett(p_pin text, p_slug text, p_navn text, p_gjengkode text, p_vertskode text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare v_slug text := lower(trim(coalesce(p_slug, ''))); v_navn text := left(trim(coalesce(p_navn, '')), 80);
  v_kode text := trim(coalesce(p_gjengkode, '')); v_vert text := trim(coalesce(p_vertskode, ''));
begin
  perform vert_admin(p_pin);
  if v_navn = '' then raise exception 'Gi gjengen et navn'; end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{1,39}$' then raise exception 'Adressen kan bare ha små bokstaver, tall og bindestrek, og minst 2 tegn'; end if;
  if length(v_kode) < 4 then raise exception 'Gjengkoden må ha minst 4 tegn'; end if;
  if length(v_vert) < 6 then raise exception 'Vertskoden må ha minst 6 tegn'; end if;
  if er_adminkode(v_vert) then raise exception 'Vertskoden kan ikke være lik adminkoden'; end if;
  begin
    insert into gjeng (slug, navn, kode_hash, vert_hash)
    values (v_slug, v_navn, crypt(lower(v_kode), gen_salt('bf')), crypt(v_vert, gen_salt('bf')));
  exception
    when unique_violation then raise exception 'Adressen /% er allerede tatt', v_slug;
    when check_violation then raise exception 'Adressen /% er reservert av nettsiden', v_slug;
  end;
  return v_slug;
end $$;

create or replace function public.gjeng_oversikt(p_pin text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform vert_admin(p_pin);
  return (select coalesce(jsonb_agg(jsonb_build_object('slug', g.slug, 'navn', g.navn,
            'har_gjengkode', g.kode_hash is not null, 'har_vertskode', g.vert_hash is not null,
            'samlinger', (select count(*) from samling s where s.gjeng_id = g.id),
            'vinlogg', (select count(*) from vinlogg l where l.gjeng_id = g.id),
            'kvelder', (select count(*) from kveld_arkiv a join samling s on s.id = a.samling_id where s.gjeng_id = g.id),
            'aktiv', (select s.tittel from lk_kveld k join samling s on s.id = k.samling_id
                      where k.aktiv and s.gjeng_id = g.id and not lk_utlopt(s.dato) limit 1),
            'neste', (select jsonb_build_object('tittel', s.tittel, 'dato', s.dato, 'dato_avtales', s.dato_avtales) from samling s
                      where s.gjeng_id = g.id and (s.dato >= current_date or s.dato_avtales)
                        and not exists (select 1 from kveld_arkiv a where a.samling_id = s.id)
                      order by s.dato_avtales, s.dato limit 1))
          order by g.navn), '[]'::jsonb) from gjeng g);
end $$;

create or replace function public.vert_gjeng_info(p_pin text, p_gjeng text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g uuid := vert_gjeng(p_pin, p_gjeng);
begin
  return (select jsonb_build_object('slug', slug, 'navn', navn, 'tilgang', tilgang, 'om_oss', om_oss,
            'har_gjengkode', kode_hash is not null, 'har_vertskode', vert_hash is not null)
          from gjeng where id = g);
end $$;

-- Til slutt, når ingen funksjoner bruker kolonnene lenger.
alter table public.gjeng drop column if exists kode_tekst;
alter table public.gjeng drop column if exists vert_tekst;
