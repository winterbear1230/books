-- ============================================================================
--  전국 도서관 독서기록 · Supabase 공용 조회 서버 (비밀번호 없음)
-- ----------------------------------------------------------------------------
--  이 파일 하나로 두 가지가 생깁니다.
--   1) 알라딘 표지 검색       : nw_search_books_start / nw_search_books_result
--   2) 전국 도서관 실시간 조회 : nw_lib_check_start   / nw_lib_check_result
--
--  · 비밀번호가 없는 공용 함수입니다. 누구나(anon 키) 부를 수 있습니다.
--  · 기존 'family'(가족 책장·독서기록)의 books / wishlist / family_* 함수는
--    읽지도 쓰지도 않습니다. 이름이 nw_ 로 시작하는 새 테이블·함수만 씁니다.
--  · 앱(library-bookshelf)은 이 두 가지만 서버에 묻고, 책 목록·별점·감상·
--    즐겨찾기 도서관은 각자 브라우저(localStorage)에 저장합니다.
--
--  실행 방법
--    Supabase 대시보드 > SQL Editor 에 이 파일 전체를 붙여넣고 RUN 한 번.
--    (여러 번 실행해도 안전합니다 — 모두 create ... if not exists / or replace)
--
--  왜 서버가 대신 조회하나요?
--    도서관 홈페이지는 다른 사이트에서 부를 수 있게 해 주는 CORS 허용 헤더를
--    주지 않아 브라우저에서 직접 열 수 없습니다. 그래서 pg_net 으로 서버가
--    받아 제목·청구기호·자료실·대출상태만 뽑아 돌려줍니다.
-- ============================================================================

create extension if not exists pg_net with schema extensions;
create schema if not exists private;
revoke all on schema private from public;
revoke all on schema private from anon, authenticated;

-- 공통 도구 -------------------------------------------------------------------
create or replace function private.nw_clean_query(p_q text)
returns text
language sql
immutable
as $$
  select left(regexp_replace(btrim(coalesce(p_q, '')), '\s+', ' ', 'g'), 80);
$$;

create or replace function private.nw_urlencode(p_text text)
returns text
language plpgsql
immutable
as $$
declare
  b   bytea;
  out text := '';
  i   int;
  c   int;
begin
  b := convert_to(coalesce(p_text, ''), 'UTF8');
  for i in 0 .. length(b) - 1 loop
    c := get_byte(b, i);
    if (c between 48 and 57) or (c between 65 and 90) or (c between 97 and 122)
       or c in (45, 46, 95, 126) then
      out := out || chr(c);
    elsif c = 32 then
      out := out || '%20';
    else
      out := out || '%' || upper(lpad(to_hex(c), 2, '0'));
    end if;
  end loop;
  return out;
end;
$$;

create or replace function private.nw_norm(p_text text)
returns text
language sql
immutable
as $$
  select regexp_replace(lower(coalesce(p_text, '')), '[^0-9a-z가-힣]', '', 'g');
$$;

revoke all on function private.nw_clean_query(text) from public, anon, authenticated;
revoke all on function private.nw_urlencode(text) from public, anon, authenticated;
revoke all on function private.nw_norm(text) from public, anon, authenticated;

-- ============================================================================
--  1. 알라딘 표지 검색 (공용)
-- ============================================================================
create table if not exists private.nw_book_cache (
  query      text primary key,
  items      jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);
revoke all on table private.nw_book_cache from public, anon, authenticated;

create table if not exists private.nw_book_jobs (
  request_id bigint primary key,
  query      text not null,
  created_at timestamptz not null default now()
);
revoke all on table private.nw_book_jobs from public, anon, authenticated;

-- 알라딘 모바일 검색 HTML → [{title, author, cover, year}]
create or replace function private.nw_aladin_parse(p_html text)
returns jsonb
language plpgsql
as $$
declare
  v_parts  text[];
  v_block  text;
  v_out    jsonb := '[]'::jsonb;
  v_cover  text;
  v_title  text;
  v_author text;
  v_year   text;
  v_text   text;
  v_lines  text[];
  i        int;
  j        int;
  n        int;
  m        int;
begin
  if p_html is null or length(p_html) = 0 then
    return '[]'::jsonb;
  end if;

  -- 검색 결과 한 칸은 'class="browse_list_box' 로 시작합니다.
  v_parts := string_to_array(p_html, 'class="browse_list_box');
  n := coalesce(array_length(v_parts, 1), 0);
  if n < 2 then return '[]'::jsonb; end if;

  for i in 2 .. least(n, 29) loop
    v_block := v_parts[i];

    -- 앞표지만 (SpineShelf 는 책등 이미지라 제외)
    v_cover := substring(v_block from '(https://image\.aladin\.co\.kr/product/[^"]*/cover[0-9]*/[^"]+\.jpg)');

    -- 제목
    v_title := substring(v_block from 'b_book_t"[^>]*>([^<]{1,200})');
    if v_title is null then
      continue;
    end if;

    -- 태그를 줄바꿈으로 바꿔 글자만 뽑습니다.
    v_text := regexp_replace(v_block, '<script[^>]*>.*?</script>', ' ', 'gn');
    v_text := regexp_replace(v_text, '<[^>]+>', E'\n', 'g');
    v_text := replace(v_text, '&amp;', '&');
    v_text := replace(v_text, '&lt;', '<');
    v_text := replace(v_text, '&gt;', '>');
    v_text := replace(v_text, '&quot;', '"');
    v_text := replace(v_text, '&#39;', '''');
    v_text := replace(v_text, '&nbsp;', ' ');

    v_lines := array(
      select btrim(x) from unnest(string_to_array(v_text, E'\n')) as x
       where btrim(x) <> ''
    );

    -- 저자: '(지은이)' 같은 표시 바로 앞 줄
    v_author := null;
    v_year := null;
    m := coalesce(array_length(v_lines, 1), 0);
    for j in 2 .. m loop
      if v_lines[j] ~ '^\((지은이|옮긴이|글|그림|엮은이|편|저|감수|기획)\)' then
        v_author := v_lines[j - 1];
        exit;
      end if;
    end loop;

    -- 출간 연도
    for j in 1 .. m loop
      if v_lines[j] ~ '^[0-9]{4}년 [0-9]{2}월$' then
        v_year := left(v_lines[j], 4);
        exit;
      end if;
    end loop;

    v_title := btrim(replace(v_title, '&amp;', '&'));
    if length(v_title) = 0 then continue; end if;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title',  v_title,
      'author', coalesce(v_author, ''),
      'year',   coalesce(v_year, ''),
      'cover',  coalesce(v_cover, ''),
      'source', '알라딘'
    ));
  end loop;

  return v_out;
end;
$$;
revoke all on function private.nw_aladin_parse(text) from public, anon, authenticated;

-- 1-1) 검색 시작
create or replace function public.nw_search_books_start(p_q text)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog, net
as $$
declare
  v_q      text;
  v_id     bigint;
  v_cached jsonb;
begin
  v_q := private.nw_clean_query(p_q);
  if length(v_q) < 1 then
    return jsonb_build_object('done', true, 'items', '[]'::jsonb);
  end if;

  select c.items into v_cached
    from private.nw_book_cache c
   where c.query = lower(v_q)
     and c.created_at > now() - interval '14 days'
     and jsonb_array_length(c.items) > 0;

  if v_cached is not null then
    return jsonb_build_object('done', true, 'items', v_cached, 'cached', true);
  end if;

  begin
    v_id := net.http_get(
      'https://www.aladin.co.kr/m/msearch.aspx',
      jsonb_build_object('searchtarget', 'book', 'searchword', v_q),
      jsonb_build_object(
        'User-Agent', 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
        'Accept-Language', 'ko-KR,ko;q=0.9',
        'Accept-Encoding', 'identity'
      ),
      7000
    );
  exception when others then
    return jsonb_build_object('done', true, 'items', '[]'::jsonb, 'error', SQLERRM);
  end;

  delete from private.nw_book_jobs where created_at < now() - interval '1 day';
  insert into private.nw_book_jobs (request_id, query)
  values (v_id, lower(v_q))
  on conflict (request_id) do nothing;

  return jsonb_build_object('done', false, 'request_id', v_id);
end;
$$;

-- 1-2) 검색 결과 확인
create or replace function public.nw_search_books_result(p_request_id bigint, p_q text)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog, net
as $$
declare
  v_body text;
  v_code int;
  v_q    text;
  v_items jsonb;
begin
  v_q := lower(private.nw_clean_query(p_q));

  select r.content, r.status_code into v_body, v_code
    from net._http_response r where r.id = p_request_id;

  if v_body is null then
    if exists (select 1 from private.nw_book_jobs j
                where j.request_id = p_request_id
                  and j.created_at < now() - interval '25 seconds') then
      delete from private.nw_book_jobs where request_id = p_request_id;
      return jsonb_build_object('done', true, 'items', '[]'::jsonb, 'error', 'timeout');
    end if;
    return jsonb_build_object('done', false);
  end if;

  v_items := private.nw_aladin_parse(v_body);

  if coalesce(v_code, 0) = 200 and length(v_q) > 0 then
    insert into private.nw_book_cache (query, items, created_at)
    values (v_q, v_items, now())
    on conflict (query) do update set items = excluded.items, created_at = now();
  end if;

  delete from net._http_response where id = p_request_id;
  delete from private.nw_book_jobs where request_id = p_request_id;

  return jsonb_build_object('done', true, 'items', v_items,
                            'error', case when coalesce(v_code, 0) = 200 then null else 'bad_page' end);
end;
$$;

-- ============================================================================
--  2. 도서관 목록 (지원 현황)
-- ============================================================================
create table if not exists private.nw_libraries (
  lib_key text primary key,
  region  text not null,
  name    text not null,
  site    text not null,
  built   boolean not null default false,   -- 실시간 조회 구현 여부
  note    text
);
revoke all on table private.nw_libraries from public, anon, authenticated;

insert into private.nw_libraries (lib_key, region, name, site, built, note) values
  ('daegu-beomeo',  '대구', '범어도서관', 'https://library.daegu.go.kr/beomeo/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, '도서관 서버가 느릴 때는 조회가 시간 초과될 수 있어요'),
  ('daegu-suseong', '대구', '수성도서관', 'https://library.daegu.go.kr/suseong/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('busan',         '부산', '부산도서관 · 시립도서관 통합', 'https://library.busan.go.kr/busanlibrary/intro/search/index.do?menu_idx=9&booktype=BOOK&search_text=', true, null),
  ('ulsan',         '울산', '울산도서관 포털 · 시 전체', 'https://library.ulsan.go.kr/lib/lib/unit/search/localList.do?searchword=', true, '청구기호·소장처는 나오고, 대출가능 여부는 도서관에 문의로 표시될 수 있어요'),
  ('daejeon',       '대전', '대전공공도서관 · 시 전체', 'https://www.u-library.kr/search/tot/result?st=KWRD&si=TOTAL&lmt0=TOTAL&searchType=tot&q=', false, '사이트가 봇 확인용 리디렉션을 걸어 서버 자동 조회가 막혀 있어요. 사이트에서 직접 확인해 주세요'),
  ('jeju',          '제주', '제주 공공도서관 · 도 전체', 'https://www.jeju.go.kr/lib/service/search/simple.htm?q=', true, null),
  ('cne',           '충남', '충청남도교육청 통합도서관', 'https://lib.cne.go.kr/api/srch/bookSearch.do?menuId=MNU_0000000000000031&searchTxt=', true, null),
  ('seoul',         '서울', '서울도서관', 'https://lib.seoul.go.kr/main/searchBrief?st=KWRD&si=TOTAL&sts=Y&searchType=&q=', false, '소장 위치를 책별로 따로 받아와야 해서 다음 단계에서 지원'),
  ('incheon',       '인천', '인천광역시립도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', false, null),
  ('gwangju',       '광주·전남', '광주통합도서관(교육청)', 'https://lib.jge.go.kr/main/site/search/bookSearch.do?search_txt=', false, null),
  ('gyeonggi',      '경기', '경기도교육청 통합도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', false, null),
  ('gangwon',       '강원', '강원특별자치도교육청 통합도서관', 'https://lib.gwe.go.kr/', false, null),
  ('chungbuk',      '충북', '충청북도교육청도서관', 'https://lib.cbe.go.kr/srch/smart2.do?cmd=SEARCH&searchWrd=', false, null),
  ('jeonbuk',       '전북', '전북특별자치도교육청 통합도서관', 'https://lib.jbe.go.kr/', false, null),
  ('gyeongbuk',     '경북', '경북도서관', 'https://www.gb.go.kr/lib/main.tc', false, null),
  ('gyeongnam',     '경남', '경남교육청 통합도서관', 'https://lib.gne.go.kr/', false, null),
  ('sejong',        '세종', '세종시립도서관', 'https://lib.sejong.go.kr/', false, null),
  ('daegu:beomeo', '대구', '수성구립 도서관(범어·황금책문화센터 등)', 'https://library.daegu.go.kr/beomeo/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:jungang', '대구', '국채보상운동기념도서관(중구)', 'https://library.daegu.go.kr/jungang/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:228', '대구', '대구광역시립2.28학생도서관(동구)', 'https://library.daegu.go.kr/228/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:228lib', '대구', '2.28민주운동기념회관(중구)', 'https://library.daegu.go.kr/228lib/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:dalseong', '대구', '대구광역시립달성도서관(달성군)', 'https://library.daegu.go.kr/dalseong/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:duryu', '대구', '대구광역시립두류도서관(달서구)', 'https://library.daegu.go.kr/duryu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:bukbu', '대구', '대구광역시립북부도서관(북구)', 'https://library.daegu.go.kr/bukbu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:seobu', '대구', '대구광역시립서부도서관(서구)', 'https://library.daegu.go.kr/seobu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:nambu', '대구', '대구광역시립남부도서관(남구)', 'https://library.daegu.go.kr/nambu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:dongbu', '대구', '대구광역시립동부도서관(동구)', 'https://library.daegu.go.kr/dongbu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:donggu', '대구', '동구립도서관(신천·안심)', 'https://library.daegu.go.kr/donggu/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:bukdh', '대구', '북구립 대현도서관', 'https://library.daegu.go.kr/bukdh/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:bukgs', '대구', '북구립 구수산도서관', 'https://library.daegu.go.kr/bukgs/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:dotory', '대구', '북구립 도토리도서관', 'https://library.daegu.go.kr/dotory/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:buktj', '대구', '북구립 태전도서관', 'https://library.daegu.go.kr/buktj/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:yeonam', '대구', '북구립 연암도서관', 'https://library.daegu.go.kr/yeonam/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:buksb', '대구', '북구립 서변숲도서관', 'https://library.daegu.go.kr/buksb/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:dalseolib', '대구', '달서구립도서관', 'https://library.daegu.go.kr/dalseolib/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:yonghak', '대구', '수성구립 용학·수성못그림책·무학숲·파동도서관', 'https://library.daegu.go.kr/yonghak/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:gosan', '대구', '수성구립 고산도서관', 'https://library.daegu.go.kr/gosan/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
  ('daegu:gw', '대구', '삼국유사군위도서관', 'https://library.daegu.go.kr/gw/intro/search/index.do?menu_idx=9&booktype=BOOK&title=', true, null),
on conflict (lib_key) do update
  set region = excluded.region, name = excluded.name, site = excluded.site,
      built = excluded.built, note = excluded.note;

-- 앱이 지원 현황을 확인할 때 (선택)
create or replace function public.nw_library_list()
returns jsonb
language sql
security definer
set search_path = private, public, pg_catalog
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'key', lib_key, 'region', region, 'name', name,
           'site', site, 'built', built, 'note', note
         ) order by region, name), '[]'::jsonb)
    from private.nw_libraries;
$$;

-- ============================================================================
--  3. 도서관 실시간 조회
-- ============================================================================
create table if not exists private.nw_lib_cache (
  lib_key    text not null,
  query      text not null,
  items      jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  primary key (lib_key, query)
);
revoke all on table private.nw_lib_cache from public, anon, authenticated;

create table if not exists private.nw_lib_jobs (
  request_id bigint primary key,
  lib_key    text not null,
  k          text not null,
  query      text not null,
  created_at timestamptz not null default now()
);
revoke all on table private.nw_lib_jobs from public, anon, authenticated;

-- 도서관별 검색 주소 -----------------------------------------------------------
create or replace function private.nw_lib_url(p_lib text, p_q text)
returns text
language sql
immutable
as $$
  select case
    when p_lib = 'daegu-beomeo'  then 'https://library.daegu.go.kr/beomeo/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&libraryCodes=BD&title=' || private.nw_urlencode(p_q)
    when p_lib = 'daegu-suseong' then 'https://library.daegu.go.kr/suseong/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&title=' || private.nw_urlencode(p_q)
    -- 대구 나머지 구·군 도서관: lib_key 를 'daegu:서브주소' 로 받습니다 (예: daegu:dalseolib)
    when p_lib ~ '^daegu:[a-z0-9]{1,20}$'
         then 'https://library.daegu.go.kr/' || split_part(p_lib, ':', 2) || '/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&title=' || private.nw_urlencode(p_q)
    when p_lib = 'busan'         then 'https://library.busan.go.kr/busanlibrary/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&search_text=' || private.nw_urlencode(p_q)
    when p_lib = 'ulsan'         then 'https://library.ulsan.go.kr/lib/lib/unit/search/localList.do?searchword=' || private.nw_urlencode(p_q)
    when p_lib = 'daejeon'       then 'https://www.u-library.kr/search/tot/result?st=KWRD&si=TOTAL&lmt0=TOTAL&searchType=tot&q=' || private.nw_urlencode(p_q)
    when p_lib = 'jeju'          then 'https://www.jeju.go.kr/tool/lib/search.jsp?q=' || private.nw_urlencode(p_q)
    when p_lib = 'cne'           then 'https://lib.cne.go.kr/api/srch/bookSearch.do?menuId=MNU_0000000000000031&searchTxt=' || private.nw_urlencode(p_q)
    else null
  end;
$$;
revoke all on function private.nw_lib_url(text, text) from public, anon, authenticated;

-- 도서관 홈페이지 주소(직접 보기 링크용) --------------------------------------
create or replace function private.nw_lib_site(p_lib text, p_q text)
returns text
language sql
stable
security definer
set search_path = private, public, pg_catalog
as $$
  select site || private.nw_urlencode(coalesce(p_q, ''))
    from private.nw_libraries where lib_key = p_lib;
$$;
revoke all on function private.nw_lib_site(text, text) from public, anon, authenticated;

-- 대구(범어·수성): value="제목///BOOK///도서관코드///등록번호///청구기호///메뉴"
create or replace function private.nw_parse_daegu(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_val   text;
  v_f     text[];
  v_title text;
  v_call  text;
  v_reg   text;
  v_loc   text;
  v_stat  text;
  v_ok    boolean;
  v_seen  text[] := array[]::text[];
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('검색결과' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '검색결과 루프 시작');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];
    v_val := substring(v_block from 'value="([^"]*///[A-Z]*BOOK///[^"]*)"');
    if v_val is null then continue; end if;
    v_f := string_to_array(v_val, '///');
    if coalesce(array_length(v_f, 1), 0) < 4 then continue; end if;
    if coalesce(v_f[2], '') like '%NONBOOK%' then continue; end if;

    v_title := btrim(regexp_replace(replace(coalesce(v_f[1], ''), ';;;', ', '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_call  := btrim(coalesce(v_f[5], ''));
    v_reg   := btrim(coalesce(v_f[4], ''));
    if length(v_reg) > 0 then
      if v_reg = any (v_seen) then continue; end if;
      v_seen := v_seen || v_reg;
    end if;

    v_loc := substring(v_block from '자료실</font>[^<]*:(.*?)</p>');
    v_loc := btrim(regexp_replace(regexp_replace(coalesce(v_loc, ''), '<[^>]*>', ' ', 'g'), '\s+', ' ', 'g'));

    v_stat := substring(v_block from '대출가능여부</font>(.*?)</p>');
    v_stat := btrim(regexp_replace(regexp_replace(coalesce(v_stat, ''), '<!--.*?-->', ' ', 'g'), '<[^>]*>', ' ', 'g'));
    v_stat := btrim(regexp_replace(v_stat, '^[\s:]+', ''));

    v_ok := (v_stat = '대출가능');

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_loc, 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', v_ok));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 부산: 검색결과 루프 블록 안에 서명·청구기호 + 상태표(소장위치/등록번호/대출가능여부)
create or replace function private.nw_parse_busan(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_title text;
  v_call  text;
  v_loc   text;
  v_stat  text;
  v_reg   text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
  v_box text;
begin
  if p_html is null or position('검색결과' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '검색결과 루프 시작');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_title := substring(v_block from 'style=''display:inline[^'']*''[^>]*>([^<]+)</span>');
    if v_title is null then
      v_title := substring(v_block from 'class="book-title"[^>]*>(.*?)</a>');
      v_title := regexp_replace(coalesce(v_title, ''), '<[^>]*>', ' ', 'g');
    end if;
    v_title := btrim(regexp_replace(replace(coalesce(v_title, ''), '&amp;', '&'), '\s+', ' ', 'g'));
    v_title := btrim(regexp_replace(v_title, '^\[\s*도서\s*\]', ''));
    if length(v_title) = 0 then continue; end if;

    v_call := substring(v_block from '청구기호</span>[^<]*:([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_box := substring(v_block from '<table[^>]*class="statusBox".*?</table>');
    v_loc := substring(v_box from '<td>([^<]*)</td>');
    v_loc := btrim(regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_reg := substring(v_box from '</td>\s*<td>([^<]*)</td>');
    v_reg := btrim(coalesce(v_reg, ''));

    v_stat := substring(v_box from '대출가능 여부 \[START\][^>]*-->\s*([^<]*)');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_loc, 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat = '대출가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 울산: li.item 안에 제목 + 청구기호/소장처/대출여부
create or replace function private.nw_parse_ulsan(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_title text;
  v_call  text;
  v_loc   text;
  v_stat  text;
  v_reg   text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('class="item"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<li class="item">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_title := substring(v_block from 'class="tit">([^<]*)');
    v_title := btrim(regexp_replace(replace(coalesce(v_title, ''), '&amp;', '&'), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_call := substring(v_block from '청구기호</dt>\s*<dd>([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_loc := substring(v_block from '소장처</dt>\s*<dd>([^<]*)');
    v_loc := btrim(regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_stat := substring(v_block from '대출여부</dt>\s*<dd>([^<]*)');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_reg := substring(v_block from '등록번호</dt>\s*<dd>([^<]*)');
    v_reg := btrim(coalesce(v_reg, ''));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_loc, 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat like '대출가능%')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 대전: li#item_ 블록 안에 서명/청구기호 + 도서관별 소장현황(div.holding)
create or replace function private.nw_parse_daejeon(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_title text;
  v_call  text;
  v_holds text[];
  v_hold  text;
  v_lib   text;
  v_stat  text;
  v_ok    boolean;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
  j int;
  m int;
begin
  if p_html is null or position('<li id="item_' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<li id="item_');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_title := substring(v_block from '<dt class="title">서명</dt>\s*<dd class="title">\s*(.*?)</dd>');
    v_title := regexp_replace(coalesce(v_title, ''), '<[^>]*>', '', 'g');
    v_title := btrim(regexp_replace(replace(replace(v_title, '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_call := substring(v_block from '<dt class="title">청구기호</dt>\s*<dd class="[^"]*">([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_holds := string_to_array(v_block, '<div class="holding">');
    m := coalesce(array_length(v_holds, 1), 0);
    if m < 2 then continue; end if;

    for j in 2 .. m loop
      v_hold := v_holds[j];

      v_lib := substring(v_hold from 'class="prevAuto"[^>]*>([^<]*)<');
      v_lib := btrim(regexp_replace(replace(coalesce(v_lib, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
      if length(v_lib) = 0 then continue; end if;

      v_stat := substring(v_hold from 'class="availableBtn [^"]*"[^>]*>([^<]*)<');
      v_stat := btrim(regexp_replace(coalesce(v_stat, ''), '\s+', ' ', 'g'));
      v_ok := (v_hold like '%availableBtn enabled%');

      v_out := v_out || jsonb_build_array(jsonb_build_object(
        'title', v_title, 'call_no', v_call, 'location', v_lib, 'reg_no', '',
        'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
        'available', v_ok));
    end loop;

    if jsonb_array_length(v_out) >= 30 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 제주: JSON(books[]) → 소장본
create or replace function private.nw_parse_jeju(p_body text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_json jsonb;
  v_out  jsonb := '[]'::jsonb;
  b      jsonb;
begin
  if p_body is null or position('"books"' in p_body) = 0 then
    return '[]'::jsonb;
  end if;
  begin
    v_json := p_body::jsonb;
  exception when others then
    return '[]'::jsonb;
  end;

  for b in select * from jsonb_array_elements(coalesce(v_json->'books', '[]'::jsonb)) loop
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title',     coalesce(b->>'title', ''),
      'author',    coalesce(b->>'author', ''),
      'call_no',   coalesce(b->>'callNo', ''),
      'location',  btrim(concat_ws(' ', b->>'libName', b->>'shelfLocCodeDesc')),
      'reg_no',    coalesce(b->>'regNo', ''),
      'status',    case when b->>'loanAble' = 'Y' then '대출가능' else '대출중' end,
      'available', (b->>'loanAble' = 'Y')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 충남교육청: li 블록 안에 서명/청구기호/자료실/대출가능여부 표
create or replace function private.nw_parse_cne(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_title text;
  v_call  text;
  v_loc   text;
  v_lib   text;
  v_stat  text;
  v_reg   text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('bookRegNo' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, 'class="bookRegNo"');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_reg := substring(v_block from 'value="([^"]*)"');
    v_reg := btrim(coalesce(v_reg, ''));

    v_title := substring(v_block from '<h3><a[^>]*>(.*?)</a>');
    v_title := btrim(regexp_replace(replace(coalesce(v_title, ''), '&amp;', '&'), '<[^>]*>', '', 'g'));
    if length(v_title) = 0 then
      v_title := substring(v_block from 'alt="([^"]*)"');
      v_title := btrim(coalesce(v_title, ''));
    end if;
    if length(v_title) = 0 then continue; end if;

    v_call := substring(v_block from '청구기호 :</dt>\s*<dd>([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_loc := substring(v_block from '자료실 :</dt>\s*<dd>([^<]*)');
    v_loc := btrim(regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_lib := substring(v_block from '<cite[^>]*>([^<]*)</cite>');
    v_lib := btrim(coalesce(v_lib, ''));

    v_stat := substring(v_block from '<th scope="col">대출가능여부</th>.*?<td>\s*([^<]*)');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call,
      'location', btrim(concat_ws(' ', v_lib, v_loc)), 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat like '대출가능%')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

revoke all on function private.nw_parse_daegu(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_busan(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_ulsan(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_daejeon(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_jeju(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_cne(text, text) from public, anon, authenticated;

-- 검색어와 제목이 서로를 포함할 때만 남깁니다(다른 책 걸러내기)
create or replace function private.nw_filter_by_title(p_items jsonb, p_query text)
returns jsonb
language sql
immutable
as $$
  select coalesce(jsonb_agg(x order by ord), '[]'::jsonb)
    from (
      select x, ord
        from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) with ordinality as t(x, ord)
       where length(private.nw_norm(p_query)) = 0
          or position(private.nw_norm(p_query) in private.nw_norm(x->>'title')) > 0
          or position(private.nw_norm(x->>'title') in private.nw_norm(p_query)) > 0
       limit 20
    ) s;
$$;
revoke all on function private.nw_filter_by_title(jsonb, text) from public, anon, authenticated;

-- 3-1) 조회 시작 --------------------------------------------------------------
create or replace function public.nw_lib_check_start(p_lib text, p_queries jsonb)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog, net
as $$
declare
  v_lib    text;
  v_item   jsonb;
  v_key    text;
  v_q      text;
  v_url    text;
  v_id     bigint;
  v_items  jsonb;
  v_req    jsonb := '[]'::jsonb;
  v_cached jsonb := '[]'::jsonb;
begin
  v_lib := lower(btrim(coalesce(p_lib, '')));

  if not exists (select 1 from private.nw_libraries l where l.lib_key = v_lib and l.built) then
    raise exception '아직 실시간 조회를 지원하지 않는 도서관이에요.' using errcode = '22023';
  end if;

  if p_queries is null or jsonb_typeof(p_queries) <> 'array' then
    return jsonb_build_object('done', true, 'requests', '[]'::jsonb, 'cached', '[]'::jsonb);
  end if;
  if jsonb_array_length(p_queries) > 15 then
    raise exception '한 번에 15권까지 찾을 수 있어요.' using errcode = '22023';
  end if;

  delete from private.nw_lib_cache where created_at < now() - interval '14 days';
  delete from private.nw_lib_jobs  where created_at < now() - interval '1 day';

  for v_item in select * from jsonb_array_elements(p_queries) loop
    v_key := coalesce(v_item->>'key', '');
    v_q   := private.nw_clean_query(v_item->>'title');
    if length(v_q) = 0 then continue; end if;

    select c.items into v_items
      from private.nw_lib_cache c
     where c.lib_key = v_lib
       and c.query = lower(v_q)
       and c.created_at > now() - interval '3 hours';

    if v_items is not null then
      v_cached := v_cached || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'copies', v_items, 'cached', true));
      continue;
    end if;

    v_url := private.nw_lib_url(v_lib, v_q);

    begin
      v_id := net.http_get(
        v_url,
        '{}'::jsonb,
        jsonb_build_object(
          'User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept-Language', 'ko-KR,ko;q=0.9',
          'Accept-Encoding', 'identity'
        ),
        20000
      );
    exception when others then
      v_cached := v_cached || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', SQLERRM));
      continue;
    end;

    insert into private.nw_lib_jobs (request_id, lib_key, k, query)
    values (v_id, v_lib, v_key, lower(v_q))
    on conflict (request_id) do nothing;

    v_req := v_req || jsonb_build_array(jsonb_build_object(
      'key', v_key, 'lib', v_lib, 'id', v_id));
  end loop;

  return jsonb_build_object(
    'done',     jsonb_array_length(v_req) = 0,
    'requests', v_req,
    'cached',   v_cached
  );
end;
$$;

-- 3-2) 조회 결과 확인 ---------------------------------------------------------
create or replace function public.nw_lib_check_result(p_ids jsonb)
returns jsonb
language plpgsql
security definer
set search_path = private, public, extensions, pg_catalog, net
as $$
declare
  v_elem   jsonb;
  v_id     bigint;
  v_key    text;
  v_lib    text;
  v_q      text;
  v_body   text;
  v_code   int;
  v_items  jsonb;
  v_done   jsonb := '[]'::jsonb;
  v_wait   jsonb := '[]'::jsonb;
begin
  if p_ids is null or jsonb_typeof(p_ids) <> 'array' then
    return jsonb_build_object('done', true, 'results', '[]'::jsonb, 'pending', '[]'::jsonb);
  end if;

  for v_elem in select * from jsonb_array_elements(p_ids) loop
    v_id := null;
    begin
      v_id := (v_elem->>'id')::bigint;
    exception when others then
      continue;
    end;
    if v_id is null then continue; end if;
    v_key := coalesce(v_elem->>'key', '');
    v_lib := coalesce(v_elem->>'lib', '');

    v_body := null;
    v_code := null;
    select r.content, r.status_code into v_body, v_code
      from net._http_response r where r.id = v_id;

    if v_body is null then
      if exists (select 1 from private.nw_lib_jobs j
                  where j.request_id = v_id
                    and j.created_at < now() - interval '60 seconds') then
        v_done := v_done || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', 'timeout'));
        delete from private.nw_lib_jobs where request_id = v_id;
      else
        v_wait := v_wait || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'id', v_id));
      end if;
      continue;
    end if;

    select j.query into v_q from private.nw_lib_jobs j where j.request_id = v_id;
    v_q := coalesce(v_q, '');

    v_items := case
      when v_lib in ('daegu-beomeo', 'daegu-suseong') then private.nw_parse_daegu(v_body, v_q)
      when v_lib like 'daegu:%'                       then private.nw_parse_daegu(v_body, v_q)
      when v_lib = 'busan'                            then private.nw_parse_busan(v_body, v_q)
      when v_lib = 'ulsan'                            then private.nw_parse_ulsan(v_body, v_q)
      when v_lib = 'daejeon'                          then private.nw_parse_daejeon(v_body, v_q)
      when v_lib = 'jeju'                             then private.nw_parse_jeju(v_body, v_q)
      when v_lib = 'cne'                              then private.nw_parse_cne(v_body, v_q)
      else '[]'::jsonb
    end;

    v_items := private.nw_filter_by_title(v_items, v_q);

    if coalesce(v_code, 0) = 200 and length(v_q) > 0 then
      insert into private.nw_lib_cache (lib_key, query, items, created_at)
      values (v_lib, v_q, v_items, now())
      on conflict (lib_key, query) do update
        set items = excluded.items, created_at = now();
    end if;

    delete from net._http_response where id = v_id;
    delete from private.nw_lib_jobs where request_id = v_id;

    v_done := v_done || jsonb_build_array(jsonb_build_object(
      'key', v_key, 'lib', v_lib, 'copies', v_items,
      'error', case when coalesce(v_code, 0) = 200 then null else 'bad_page' end));
  end loop;

  return jsonb_build_object(
    'done',    jsonb_array_length(v_wait) = 0,
    'results', v_done,
    'pending', v_wait
  );
end;
$$;

-- ============================================================================
--  4. 앱(anon 키)에 실행 권한만 부여
-- ============================================================================
revoke all on function public.nw_search_books_start(text) from public;
revoke all on function public.nw_search_books_result(bigint, text) from public;
revoke all on function public.nw_lib_check_start(text, jsonb) from public;
revoke all on function public.nw_lib_check_result(jsonb) from public;
revoke all on function public.nw_library_list() from public;

grant execute on function public.nw_search_books_start(text) to anon, authenticated;
grant execute on function public.nw_search_books_result(bigint, text) to anon, authenticated;
grant execute on function public.nw_lib_check_start(text, jsonb) to anon, authenticated;
grant execute on function public.nw_lib_check_result(jsonb) to anon, authenticated;
grant execute on function public.nw_library_list() to anon, authenticated;

notify pgrst, 'reload schema';

-- ----------------------------------------------------------------------------
-- 확인용 (선택)
--   select public.nw_search_books_start('불편한 편의점');
--   select public.nw_lib_check_start('jeju', '[{"key":"a","title":"불편한 편의점"}]'::jsonb);
--   select public.nw_library_list();
-- ----------------------------------------------------------------------------
