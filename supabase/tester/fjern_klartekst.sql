-- Test av 30_fjern_klartekst.sql: ingen får lest kodene, og samme kode logger ikke ut gjengen. Rulles tilbake til slutt.
do $t$
declare r text := ''; adm text; vert text; n1 uuid; n2 uuid; h jsonb;
begin
  update innstillinger set pin_hash = extensions.crypt('midlertidig-testpin', extensions.gen_salt('bf', 4)) where id = 1;
  adm := vert_start_okt('midlertidig-testpin')->>'okt';
  perform gjeng_opprett(adm, 'test-koder', 'Testkoder', 'BlaaKode', 'vert-kode-1');
  r := r || format('KOLONNER MED KLARTEKST: %s | ', (select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'gjeng' and column_name in ('kode_tekst', 'vert_tekst')));
  r := r || format('KODE I RADEN: %s | ', (select to_jsonb(g)::text ~* 'blaakode|vert-kode-1' from gjeng g where slug = 'test-koder'));
  select e into h from jsonb_array_elements(gjeng_oversikt(adm)) e where e->>'slug' = 'test-koder';
  r := r || format('ADMIN SER KODER: %s, satt=%s/%s | ', h ?| array['gjengkode', 'vertskode'], h->>'har_gjengkode', h->>'har_vertskode');
  vert := vert_start_okt('vert-kode-1', 'test-koder')->>'okt';
  h := vert_gjeng_info(vert, 'test-koder');
  r := r || format('VERT INNE: %s, SER KODER: %s | ', vert is not null, h ?| array['gjengkode', 'vertskode']);
  select tilgang into n1 from gjeng where slug = 'test-koder';
  perform gjeng_sett_koder(vert, 'test-koder', 'BLAAKODE', null);
  select tilgang into n2 from gjeng where slug = 'test-koder';
  r := r || format('SAMME KODE: nøkkel beholdt=%s | ', n1 = n2);
  perform gjeng_sett_koder(vert, 'test-koder', 'ny-kode', 'ny-vertskode');
  select tilgang into n2 from gjeng where slug = 'test-koder';
  r := r || format('NY KODE: nøkkel byttet=%s, gammel=%s, ny inne=%s, ny vert inne=%s', n1 <> n2, gjeng_logg_inn('test-koder', 'blaakode')->>'feil',
    (gjeng_logg_inn('test-koder', 'NY-KODE')->>'tilgang') is not null, (vert_start_okt('ny-vertskode', 'test-koder')->>'okt') is not null);
  raise exception 'TESTRESULTAT (rulles tilbake): %', r;
end $t$;
