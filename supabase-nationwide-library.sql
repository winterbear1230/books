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
--  지금 실시간 조회가 되는 곳 (nw_library_list 로 확인)
--    서울  서울도서관 / 서울특별시교육청 통합도서관 23곳 / 강남구립 14곳 / 중랑구립 6곳 /
--          마포구립 6곳 / 용산구립 2곳 / 구로구립 12곳
--          (중구립은 누리집 인증서 문제, 서대문구립은 누리집 차단으로 사이트 바로 열기로 안내)
--    인천  인천광역시 통합도서관 8곳 (인천·청라국제·청라호수·영종하늘·마전·송도국제기구·시청 자료실)
--    경기  경기도교육청 통합도서관 11곳 / 파주시립 21곳 / 성남시립 18곳 / 용인시립 19곳 /
--          고양시립 18곳 / 오산시립 7곳 / 포천시립 7곳 /
--          군포시립 6곳 (중앙·산본·당동·대야·부곡·어린이도서관) /
--          시흥시립 13곳 / 양주시립 8곳 / 남양주시립 13곳
--    강원  원주시립 7곳
--    대구  시립·구립(범어·수성·중앙·달성 등) / 부산 시립 통합 / 울산 시 전체
--    광주  전남광주통합특별시교육청 통합도서관 6곳
--    경북  경상북도교육청 통합도서관 25곳
--    충남교육청 통합 / 제주 도 전체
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

-- 지역 통합도서관 코드 묶음 ------------------------------------------------
create or replace function private.nw_sen_codes()
returns text
language sql
immutable
as $$
  select '111003,111004,111005,111548,111006,111007,111008,111009,111010,111022,'
      || '111011,111012,111013,111014,111031,111016,111030,111015,111017,111018,'
      || '111019,111020,111021';
$$;

create or replace function private.nw_goe_codes()
returns text
language sql
immutable
as $$
  select 'libraryCodes=MA&_libraryCodes=on&libraryCodes=MH&_libraryCodes=on&'
      || 'libraryCodes=MG&_libraryCodes=on&libraryCodes=MJ&_libraryCodes=on&'
      || 'libraryCodes=MK&_libraryCodes=on&libraryCodes=MB&_libraryCodes=on&'
      || 'libraryCodes=ME&_libraryCodes=on&libraryCodes=MC&_libraryCodes=on&'
      || 'libraryCodes=MF&_libraryCodes=on&libraryCodes=MD&_libraryCodes=on&'
      || 'libraryCodes=ML&_libraryCodes=on';
$$;
revoke all on function private.nw_sen_codes() from public, anon, authenticated;
revoke all on function private.nw_goe_codes() from public, anon, authenticated;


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
  ('gwangju',       '광주·전남', '광주통합도서관(교육청)', 'https://lib.jge.go.kr/main/site/search/bookSearch.do?search_txt=', false, null),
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
  ('seoul', '서울', '서울도서관', 'https://lib.seoul.go.kr/main/searchBrief?st=KWRD&si=TOTAL&sts=Y&searchType=&q=', true, '소장 상세를 책마다 한 번 더 받아 와서 조금 느릴 수 있어요'),
  ('sen', '서울', '서울특별시교육청 통합도서관 · 23곳', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111003,111004,111005,111548,111006,111007,111008,111009,111010,111022,111011,111012,111013,111014,111031,111016,111030,111015,111017,111018,111019,111020,111021&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111003', '서울', '서울교육청 강남도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111003&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111004', '서울', '서울교육청 강동도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111004&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111005', '서울', '서울교육청 강서도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111005&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111548', '서울', '서울교육청 강서도서관 가양관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111548&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111006', '서울', '서울교육청 개포도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111006&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111007', '서울', '서울교육청 고덕평생학습관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111007&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111008', '서울', '서울교육청 고척도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111008&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111009', '서울', '서울교육청 구로도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111009&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111010', '서울', '서울교육청 남산도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111010&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111022', '서울', '서울교육청 노원평생학습관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111022&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111011', '서울', '서울교육청 도봉도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111011&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111012', '서울', '서울교육청 동대문도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111012&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111013', '서울', '서울교육청 동작도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111013&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111014', '서울', '서울교육청 마포도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111014&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111031', '서울', '서울교육청 마포평생학습관 아현분관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111031&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111016', '서울', '서울교육청 서대문도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111016&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111030', '서울', '서울교육청 송파도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111030&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111015', '서울', '서울교육청 양천도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111015&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111017', '서울', '서울교육청 어린이도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111017&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111018', '서울', '서울교육청 영등포도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111018&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111019', '서울', '서울교육청 용산도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111019&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111020', '서울', '서울교육청 정독도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111020&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('sen:111021', '서울', '서울교육청 종로도서관', 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=111021&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=', true, null),
  ('incheon', '인천', '인천광역시 통합도서관 · 8곳', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:ma', '인천', '인천도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:md', '인천', '청라국제도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:me', '인천', '청라호수도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:mc', '인천', '영종하늘도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:mf', '인천', '마전도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:mb', '인천', '송도국제기구도서관', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:mg', '인천', '인천시청 행정자료실', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  ('incheon:mh', '인천', '인천시청 의회자료실', 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=', true, null),
  -- 예전 통합 키(유령 행). 경기교육청 도서관은 goe:ma 처럼 도서관별 키로 조회하므로
  -- 이 줄은 built=false 로 내려 둡니다(주소가 없어 no_url 로 실패하던 행).
  ('gyeonggi', '경기', '경기도교육청 통합도서관 · 11곳', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', false, '경기교육청 도서관은 goe:ma 처럼 도서관별 키로 조회합니다(예전 통합 키라 쓰지 않음)'),
  ('goe:ma', '경기', '경기교육청 중앙도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mh', '경기', '경기교육청 성남도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mg', '경기', '경기교육청 과천도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mj', '경기', '경기교육청 화성도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mk', '경기', '경기교육청 의정부도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mb', '경기', '경기교육청 평택도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:me', '경기', '경기교육청 포천도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mc', '경기', '경기교육청 광주도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:mf', '경기', '경기교육청 김포도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:md', '경기', '경기교육청 여주가남도서관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  ('goe:ml', '경기', '경기교육청 평생학습관', 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=', true, null),
  -- 군포시립도서관 (Pyxis JSON API · 지점 id 로 그 지점 소장본만 조회)
  ('gunpo',   '경기', '군포시립도서관 · 시 전체', 'https://www.gunpolib.go.kr/#/search/si?all=1%7Ck%7Ca%7C', true, '중앙·산본·당동·대야·부곡·어린이도서관과 작은도서관 소장본이 함께 나와요'),
  ('gunpo:6', '경기', '군포 중앙도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=6&all=1%7Ck%7Ca%7C', true, null),
  ('gunpo:1', '경기', '군포 산본도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=1&all=1%7Ck%7Ca%7C', true, null),
  ('gunpo:2', '경기', '군포 당동도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=2&all=1%7Ck%7Ca%7C', true, null),
  ('gunpo:3', '경기', '군포 대야도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=3&all=1%7Ck%7Ca%7C', true, null),
  ('gunpo:9', '경기', '군포 부곡도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=9&all=1%7Ck%7Ca%7C', true, null),
  ('gunpo:4', '경기', '군포 어린이도서관', 'https://www.gunpolib.go.kr/#/search/si?branch=4&all=1%7Ck%7Ca%7C', true, null),
  -- 구로구립도서관 (Pyxis JSON API · 지점 id 로 그 지점 소장본만 조회)
  ('pyxis:lib.guro.go.kr:35', '서울', '구로 개봉도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:32', '서울', '구로 개봉어린이도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:59', '서울', '구로 고척열린도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:28', '서울', '구로 온누리도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:42', '서울', '구로 구로기적의도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:63', '서울', '구로 구로미래도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:39', '서울', '구로 궁동어린이도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:36', '서울', '구로 글마루한옥어린이도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:1', '서울', '구로 꿈나무도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:31', '서울', '구로 꿈마을도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:34', '서울', '구로 하늘도서관', 'https://lib.guro.go.kr/', true, null),
  ('pyxis:lib.guro.go.kr:57', '서울', '구로 항동푸른도서관', 'https://lib.guro.go.kr/', true, null),
  -- 시흥시립도서관 (Pyxis JSON API · 지점 id)
  ('pyxis:lib.siheung.go.kr:1', '경기', '시흥 중앙도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:11', '경기', '시흥 군자도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:12', '경기', '시흥 능곡도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:2', '경기', '시흥 대야도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:14', '경기', '시흥 매화도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:73', '경기', '시흥 목감도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:75', '경기', '시흥 배곧도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:3', '경기', '시흥 소래빛도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:13', '경기', '시흥 신천도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:4', '경기', '시흥 월곶도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:81', '경기', '시흥 은계도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:16', '경기', '시흥 장곡도서관', 'https://lib.siheung.go.kr/', true, null),
  ('pyxis:lib.siheung.go.kr:10', '경기', '시흥 정왕어린이도서관', 'https://lib.siheung.go.kr/', true, null),
  -- 양주시립도서관 (도서관별 누리집 주소 앞칸이 그 도서관 검색창)
  ('yangju:gulib', '경기', '양주 고읍도서관', 'https://www.libyj.go.kr/gulib/index.do', true, null),
  ('yangju:gjlib', '경기', '양주 광적도서관', 'https://www.libyj.go.kr/gjlib/index.do', true, null),
  ('yangju:childlib', '경기', '양주 꿈나무도서관', 'https://www.libyj.go.kr/childlib/index.do', true, null),
  ('yangju:nmlib', '경기', '양주 남면도서관', 'https://www.libyj.go.kr/nmlib/index.do', true, null),
  ('yangju:dklib', '경기', '양주 덕계도서관', 'https://www.libyj.go.kr/dklib/index.do', true, null),
  ('yangju:djlib', '경기', '양주 덕정도서관', 'https://www.libyj.go.kr/djlib/index.do', true, null),
  ('yangju:hmlib', '경기', '양주 양주희망도서관', 'https://www.libyj.go.kr/hmlib/index.do', true, null),
  ('yangju:ojlake', '경기', '양주 옥정호수도서관', 'https://www.libyj.go.kr/ojlake/index.do', true, null),
  -- 남양주시립도서관 (도서관별 누리집 주소 앞칸)
  ('namyangju:bnae', '경기', '남양주 별내도서관', 'http://lib.nyj.go.kr/bnae', true, null),
  ('namyangju:bbit', '경기', '남양주 별빛도서관', 'http://lib.nyj.go.kr/bbit', true, null),
  ('namyangju:onam', '경기', '남양주 오남도서관', 'http://lib.nyj.go.kr/onam', true, null),
  ('namyangju:waboo', '경기', '남양주 와부도서관', 'http://lib.nyj.go.kr/waboo', true, null),
  ('namyangju:lsy', '경기', '남양주 이석영뉴미디어도서관', 'http://lib.nyj.go.kr/lsy', true, null),
  ('namyangju:jyy', '경기', '남양주 정약용도서관', 'http://lib.nyj.go.kr/jyy', true, null),
  ('namyangju:jingeon', '경기', '남양주 진건도서관', 'http://lib.nyj.go.kr/jingeon', true, null),
  ('namyangju:jinjeop', '경기', '남양주 진접도서관', 'http://lib.nyj.go.kr/jinjeop', true, null),
  ('namyangju:jinjeopgw', '경기', '남양주 진접푸른숲도서관', 'http://lib.nyj.go.kr/jinjeopgw', true, null),
  ('namyangju:toegyewon', '경기', '남양주 퇴계원도서관', 'http://lib.nyj.go.kr/toegyewon', true, null),
  ('namyangju:pynae', '경기', '남양주 평내도서관', 'http://lib.nyj.go.kr/pynae', true, null),
  ('namyangju:hp', '경기', '남양주 호평도서관', 'http://lib.nyj.go.kr/hp', true, null),
  ('namyangju:hwado', '경기', '남양주 화도도서관', 'http://lib.nyj.go.kr/hwado', true, null),
  -- 원주시립도서관 (검색 화면 GET · 시 전체 도서관이 함께 나옴)
  ('wonju', '강원', '원주시립도서관 · 7곳', 'https://lib.wonju.go.kr/tj/menu/967/book/search?searchCondition=searchTxt&searchInput=', true, '중앙·태장·미리내·샘마루·그림책·중천철학·생각자람과 동네 작은도서관 소장본이 함께 나와요'),
  ('jge',    '광주', '전남광주통합특별시교육청 통합도서관 · 6곳', 'https://lib.jge.go.kr/main/site/search/bookSearch.do?search_txt=', true, null),
  ('gn',     '서울', '강남구립도서관 · 27곳', 'https://library.gangnam.go.kr/intro/index.do', true, null),
  ('jungnang', '서울', '중랑구립도서관 · 6곳', 'https://jungnanglib.seoul.kr/intro/index.do', true, '동네 작은도서관 소장본까지 함께 나와요'),
  ('junggu', '서울', '중구립도서관 · 19곳', 'https://www.junggulib.or.kr/index.do', false, '누리집 인증서 문제로 서버 자동 조회가 막혀 있어요. 사이트에서 직접 확인해 주세요'),
  ('paju',   '경기', '파주시립도서관 · 21곳', 'https://lib.paju.go.kr/jalib/index.do', true, null),
  ('gbelib', '경북', '경상북도교육청 통합도서관 · 25곳', 'https://www.gbelib.kr/gbelib/intro/totalSearch/index.do?menu_idx=150&search_text=', true, '책마다 소장 상세를 한 번 더 받아 와서 조금 느릴 수 있어요. 고른 도서관에 없으면 같은 책을 가진 다른 경북교육청 도서관 소장본이 나올 수 있어요'),
  ('snlib',   '경기', '성남시립도서관 · 18곳', 'https://www.snlib.go.kr/intro/index.do', true, null),
  ('yongin',  '경기', '용인시립도서관 · 19곳', 'https://lib.yongin.go.kr/intro/index.do', true, null),
  ('goyang',  '경기', '고양시립도서관 · 18곳', 'https://www.goyanglib.or.kr/center/index.do', true, null),
  ('osan',    '경기', '오산시립도서관 · 7곳', 'https://osanlibrary.go.kr/intro/index.do', true, null),
  ('pocheon', '경기', '포천시립도서관 · 7곳', 'https://lib.pocheon.go.kr/intro/index.do', true, null),
  ('yeoncheon','경기', '연천군립도서관 · 2곳', 'https://library.yeoncheon.go.kr/menu/10039/program/30005/searchResultList.do?searchType=SIMPLE&searchKey=TITLE&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20&searchManageCode=ALL&searchKeyword=', false, '누리집이 서버 자동 조회를 막아 두어 사이트로 바로 연결해요'),
  ('mapo',    '서울', '마포구립도서관 · 6곳', 'https://mplib.mapo.go.kr/mcl/index.do', true, null),
  ('yslib',   '서울', '용산구립도서관 · 2곳', 'https://www.yslibrary.or.kr/dream/index.do', true, null),
  ('sdm',     '서울', '서대문구립도서관 · 3곳', 'https://lib.sdm.or.kr/sdmlib/program/searchResultList.do?searchType=SIMPLE&searchCategory=BOOK&searchKey=TITLE&searchSort=KEY&searchOrder=DESC&searchRecordCount=20&searchBookClass=ALL&currentPageNo=1&viewStatus=TEXT&preSearchKey=TITLE&reSearchYn=N&searchLibraryArr=&searchRoom=&searchKeyword=', false, '누리집이 서버 자동 조회를 막아 두어 사이트로 바로 연결해요')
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

-- 제목 뽑기·다른 책 걸러내기 규칙을 바꿨으므로, 예전 규칙으로 저장해 둔 캐시는 모두 지웁니다.
-- (캐시는 3시간짜리 임시값이라 지워도 다음 조회 때 도서관에서 다시 받아 옵니다.
--  서대문(sdm)·연천(yeoncheon)은 사이트 바로 열기로 바꿔 서버가 읽지 않고,
--  충남교육청(cne)·고양(goyang)처럼 주소·파서를 고친 곳의 예전 결과도 이 한 줄로 함께 비워집니다
--  — 이 파일을 Run 할 때 한 번만 지웁니다.)
delete from private.nw_lib_cache;

create table if not exists private.nw_lib_jobs (
  request_id bigint primary key,
  lib_key    text not null,
  k          text not null,
  query      text not null,
  created_at timestamptz not null default now()
);
-- 서울도서관·경북교육청은 검색(1) → 소장 상세(2) 두 번 받아옵니다. 나머지는 늘 1단계입니다.
alter table private.nw_lib_jobs add column if not exists stage int not null default 1;
-- 앱이 고른 도서관 이름(경북처럼 여러 도서관 결과가 섞여 오는 곳에서 한 곳을 골라낼 때 씁니다)
alter table private.nw_lib_jobs add column if not exists lib_name text;
revoke all on table private.nw_lib_jobs from public, anon, authenticated;

-- 도서관별 조회 요청(주소 + 방식) ---------------------------------------------
--   GET 으로 검색 결과를 바로 주는 곳: 서울도서관 / 서울교육청 / 경기교육청 / (기존)
--   POST 로만 답하는 곳: 인천광역시 통합도서관 (본문 없이 주소에 검색어를 실어 보냅니다)
create or replace function private.nw_lib_call(p_lib text, p_q text)
returns jsonb
language sql
immutable
as $$
  select case
    when p_lib = 'seoul'            then jsonb_build_object('m', 'GET', 'url',
      'https://lib.seoul.go.kr/main/searchBrief?st=KWRD&si=TOTAL&sts=Y&searchType=&q=' || private.nw_urlencode(p_q))
    when p_lib = 'sen'              then jsonb_build_object('m', 'GET', 'url',
      'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=' || private.nw_sen_codes()
      || '&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&rowCount=20&search_text=' || private.nw_urlencode(p_q))
    when p_lib ~ '^sen:[0-9]{6}$'   then jsonb_build_object('m', 'GET', 'url',
      'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&locExquery=' || split_part(p_lib, ':', 2)
      || '&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&rowCount=20&search_text=' || private.nw_urlencode(p_q))
    when p_lib = 'incheon'          then jsonb_build_object('m', 'POST', 'url',
      'https://www.incheonlib.go.kr/sch/bsch/reSearchList.do?searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib ~ '^incheon:[a-z]{2}$' then jsonb_build_object('m', 'POST', 'url',
      'https://www.incheonlib.go.kr/sch/bsch/reSearchList.do?searchLibMngCd=' || upper(split_part(p_lib, ':', 2))
      || '&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'goe'              then jsonb_build_object('m', 'GET', 'url',
      'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&viewPage=1&booktype=BOOK&rowCount=20&title='
      || private.nw_urlencode(p_q) || '&' || private.nw_goe_codes())
    when p_lib ~ '^goe:[a-z]{2}$'   then jsonb_build_object('m', 'GET', 'url',
      'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&viewPage=1&booktype=BOOK&rowCount=20&title='
      || private.nw_urlencode(p_q) || '&libraryCodes=' || upper(split_part(p_lib, ':', 2)) || '&_libraryCodes=on')
    when p_lib = 'daegu-beomeo'     then jsonb_build_object('m', 'GET', 'url',
      'https://library.daegu.go.kr/beomeo/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&libraryCodes=BD&title=' || private.nw_urlencode(p_q))
    when p_lib = 'daegu-suseong'    then jsonb_build_object('m', 'GET', 'url',
      'https://library.daegu.go.kr/suseong/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&title=' || private.nw_urlencode(p_q))
    when p_lib ~ '^daegu:[a-z0-9]{1,20}$' then jsonb_build_object('m', 'GET', 'url',
      'https://library.daegu.go.kr/' || split_part(p_lib, ':', 2) || '/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&title=' || private.nw_urlencode(p_q))
    when p_lib = 'busan'            then jsonb_build_object('m', 'GET', 'url',
      'https://library.busan.go.kr/busanlibrary/intro/search/index.do?menu_idx=9&viewPage=1&booktype=BOOK&search_text=' || private.nw_urlencode(p_q))
    when p_lib = 'ulsan'            then jsonb_build_object('m', 'GET', 'url',
      'https://library.ulsan.go.kr/lib/lib/unit/search/localList.do?searchword=' || private.nw_urlencode(p_q))
    when p_lib = 'daejeon'          then jsonb_build_object('m', 'GET', 'url',
      'https://www.u-library.kr/search/tot/result?st=KWRD&si=TOTAL&lmt0=TOTAL&searchType=tot&q=' || private.nw_urlencode(p_q))
    when p_lib = 'jeju'             then jsonb_build_object('m', 'GET', 'url',
      'https://www.jeju.go.kr/tool/lib/search.jsp?q=' || private.nw_urlencode(p_q))
    when p_lib = 'cne'              then jsonb_build_object('m', 'GET', 'url',
      'https://lib.cne.go.kr/api/srch/bookSearch.do?menuId=MNU_0000000000000031&searchTxt=' || private.nw_urlencode(p_q))
    when p_lib = 'jge'              then jsonb_build_object('m', 'GET', 'url',
      'https://lib.jge.go.kr/main/site/search/bookSearch.do?cmd_name=bookandnonbooksearch&search_type=TOTAL'
      || '&search_item=search_title&manage_code=MA,MB,MC,MD,ME,MF&search_txt=' || private.nw_urlencode(p_q))
    when p_lib = 'gn'               then jsonb_build_object('m', 'GET', 'url',
      'https://library.gangnam.go.kr/intro/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'paju'             then jsonb_build_object('m', 'GET', 'url',
      'https://lib.paju.go.kr/jalib/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'jungnang'         then jsonb_build_object('m', 'GET', 'url',
      'https://jungnanglib.seoul.kr/intro/menu/10003/program/30001/searchResultList.do?searchType=SIMPLE'
      || '&searchKey=TITLE&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1'
      || '&searchDisplay=20&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'junggu'           then jsonb_build_object('m', 'GET', 'url',
      'https://www.junggulib.or.kr/SJGL/program/searchResultList.do?searchType=SIMPLE'
      || '&searchKey=TITLE&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1'
      || '&searchDisplay=20&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'gbelib'           then jsonb_build_object('m', 'GET', 'url',
      'https://www.gbelib.kr/gbelib/intro/totalSearch/index.do?menu_idx=150&total_search_type=TOTAL'
      || '&search_text=' || private.nw_urlencode(p_q))
    -- 성남 / 마포 / 포천 / 용산 / 연천: 목록 한 줄에 소장본 한 권이 바로 오는 누리집
    when p_lib = 'snlib'            then jsonb_build_object('m', 'GET', 'url',
      'https://www.snlib.go.kr/intro/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'mapo'             then jsonb_build_object('m', 'GET', 'url',
      'https://mplib.mapo.go.kr/mcl/PGM3007/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'pocheon'          then jsonb_build_object('m', 'GET', 'url',
      'https://lib.pocheon.go.kr/intro/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib = 'yslib'            then jsonb_build_object('m', 'GET', 'url',
      'https://www.yslibrary.or.kr/dream/searchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    -- 연천: http 는 303 으로 https 로 넘기고(pg_net 은 리다이렉트를 못 따라갑니다),
    --   검색 주소도 사이트 검색폼이 쓰는 /menu/10039/program/30005/searchResultList.do 여야 결과가 나옵니다.
    when p_lib = 'yeoncheon'        then jsonb_build_object('m', 'GET', 'url',
      'https://library.yeoncheon.go.kr/menu/10039/program/30005/searchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    -- 군포시립도서관: 화면(AngularJS)이 스스로 부르는 JSON 검색 API 를 그대로 씁니다.
    --   collections/1 = 일반 도서 검색. all=k|a|검색어 는 서지 제목·저자·키워드 검색
    --   (화면이 보내는 형식 그대로, | 는 %7C), branch=<지점 id> 를 붙이면 그 지점 소장본만 옵니다.
    --   지점 id : 중앙 6 · 산본 1 · 당동 2 · 대야 3 · 부곡 9 · 어린이 4
    --   (당정문화 10 · 이동 5 · 작은도서관들도 같은 API 로 조회됩니다)
    when p_lib = 'gunpo'            then jsonb_build_object('m', 'GET', 'url',
      'https://www.gunpolib.go.kr/pyxis-api/1/collections/1/search?all=k%7Ca%7C'
      || private.nw_urlencode(p_q) || '&max=30')
    when p_lib ~ '^gunpo:[0-9]{1,3}$' then jsonb_build_object('m', 'GET', 'url',
      'https://www.gunpolib.go.kr/pyxis-api/1/collections/1/search?all=k%7Ca%7C'
      || private.nw_urlencode(p_q) || '&max=30&branch=' || split_part(p_lib, ':', 2))
    -- 용인 / 고양 / 오산 / 서대문: 같은 누리집 계열이지만 검색 주소와 인자가 다릅니다
    --   (searchLibraryArr 를 빈 값으로 꼭 보내야 전체 도서관을 찾습니다)
    when p_lib in ('yongin', 'goyang', 'osan', 'sdm') then jsonb_build_object('m', 'GET', 'url',
      case p_lib
        when 'yongin' then 'https://lib.yongin.go.kr/intro/plusSearchResultList.do?'
        when 'goyang' then 'https://www.goyanglib.or.kr/center/program/searchResultList.do?'
        when 'osan'   then 'https://osanlibrary.go.kr/intro/program/plusSearchResultList.do?'
        else               'https://lib.sdm.or.kr/sdmlib/program/searchResultList.do?'
      end
      || 'searchType=SIMPLE&searchCategory=BOOK&searchKey=TITLE&searchSort=KEY&searchOrder=DESC'
      || '&searchRecordCount=20&searchBookClass=ALL&currentPageNo=1&viewStatus=TEXT&preSearchKey=TITLE'
      || '&reSearchYn=N&searchLibraryArr=&searchRoom=&searchKeyword=' || private.nw_urlencode(p_q))
    -- 구로·시흥처럼 Pyxis 를 쓰는 곳: pyxis:<호스트>[:지점 id]
    --   화면(AngularJS)이 스스로 부르는 JSON 검색 API 그대로. branch=<지점 id> 면 그 지점 소장본만.
    when p_lib ~ '^pyxis:[a-z0-9.\-]+(:[0-9]{1,4})?$' then jsonb_build_object('m', 'GET', 'url',
      'https://' || split_part(p_lib, ':', 2) || '/pyxis-api/1/collections/1/search?all=k%7Ca%7C'
      || private.nw_urlencode(p_q) || '&max=30'
      || case when length(split_part(p_lib, ':', 3)) > 0
              then '&branch=' || split_part(p_lib, ':', 3) else '' end)
    -- 양주·남양주: 도서관별 누리집 주소 앞칸이 곧 그 도서관 검색창 (yangju:ojlake · namyangju:jyy)
    when p_lib ~ '^yangju:[a-z]+$'      then jsonb_build_object('m', 'GET', 'url',
      'https://www.libyj.go.kr/' || split_part(p_lib, ':', 2) || '/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    when p_lib ~ '^namyangju:[a-z]+$'   then jsonb_build_object('m', 'GET', 'url',
      'https://lib.nyj.go.kr/' || split_part(p_lib, ':', 2) || '/plusSearchResultList.do?searchType=SIMPLE&searchKey=TITLE'
      || '&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20'
      || '&searchManageCode=ALL&searchKeyword=' || private.nw_urlencode(p_q))
    -- 원주시립도서관: 검색 화면이 그대로 form(GET) 으로 결과를 그려 줍니다. 시 전체 도서관이 함께 나옵니다.
    when p_lib = 'wonju'            then jsonb_build_object('m', 'GET', 'url',
      'https://lib.wonju.go.kr/tj/menu/967/book/search?search=true&searchType=&page=1&size=20'
      || '&searchCondition=searchTxt&searchInput=' || private.nw_urlencode(p_q))
    else null
  end;
$$;
revoke all on function private.nw_lib_call(text, text) from public, anon, authenticated;
drop function if exists private.nw_lib_url(text, text);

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
    v_stat := btrim(regexp_replace(v_stat, '\s+', ' ', 'g'));

    v_ok := (v_stat ~ '^대출\s*가능');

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
      'available', (v_stat ~ '^대출\s*가능')));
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
  v_cb    text;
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

    -- 제목: 책 이름 칸(<h3><a …>제목</a>)의 '태그 없는 글자'만 뽑습니다.
    --   (예전에는 카드 안쪽을 통째로 삼켜 저자·발행처·청구기호까지 제목에 들어왔습니다)
    v_title := substring(v_block from '<h3><a[^>]*>([^<]*)</a>');
    if v_title is null then
      v_title := substring(v_block from '<h3>(.*?)</h3>');
    end if;
    v_title := btrim(regexp_replace(replace(coalesce(v_title, ''), '&amp;', '&'), '<[^>]*>', '', 'g'));
    v_title := regexp_replace(v_title, '\s+', ' ', 'g');
    if length(v_title) = 0 then
      v_title := btrim(coalesce(substring(v_block from 'alt="([^"]*)"'), ''));
    end if;
    if length(v_title) = 0 then continue; end if;

    v_call := substring(v_block from '청구기호 :</dt>\s*<dd>([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_loc := substring(v_block from '자료실 :</dt>\s*<dd>([^<]*)');
    v_loc := btrim(regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_lib := substring(v_block from '<cite[^>]*>([^<]*)</cite>');
    v_lib := btrim(coalesce(v_lib, ''));

    -- 대출가능여부: 표 머리글 위치를 찾아 그 뒤 첫 <td> 를 봅니다.
    --   (줄바꿈이 끼어 있어도 뽑히도록 점(.)에 기대지 않고 잘라 씁니다)
    v_stat := null;
    if position('대출가능여부</th>' in v_block) > 0 then
      v_cb := substr(v_block, position('대출가능여부</th>' in v_block));
      v_stat := substring(v_cb from '<td>\s*([^<]*)');
    end if;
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

-- 서울도서관 1단계: 통합검색 '간략' 목록 → [{title, ctrl}]
--   상세 소장정보는 책마다 주소가 달라 한 번 더 받아와야 합니다.
create or replace function private.nw_parse_seoul_brief(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_ctrl  text;
  v_title text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('<li id="item_' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<li id="item_');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_ctrl := substring(v_block from '^\s*([A-Z0-9]{6,20})"');
    if v_ctrl is null then continue; end if;

    v_title := substring(v_block from 'alt="([^"]*?) 표지이미지');
    if v_title is null then
      v_title := substring(v_block from '<em>([^<]*)</em>');
    end if;
    v_title := btrim(regexp_replace(
                 replace(replace(coalesce(v_title, ''), '&amp;', '&'), '&nbsp;', ' '),
                 '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_out := v_out || jsonb_build_array(jsonb_build_object('title', v_title, 'ctrl', v_ctrl));
    if jsonb_array_length(v_out) >= 10 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 서울도서관 2단계: 상세 페이지의 소장 표(등록번호/청구기호/자료실/도서상태)
create or replace function private.nw_parse_seoul_detail(p_html text, p_query text)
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
  if p_html is null or position('accessionNo' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<tr class="footable-detail-show"');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_reg := substring(v_block from '<td class="accessionNo">([^<]*)</td>');
    v_reg := btrim(coalesce(v_reg, ''));

    v_call := substring(v_block from '<td class="callNum"[^>]*>([^<]*)</td>');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_loc := substring(v_block from '<td class="location">([^<]*)</td>');
    v_loc := btrim(regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    -- 두 번째 location 칸에 도서상태(대출가능/대출중/대출불가)가 들어 있습니다
    v_stat := substring(v_block from '<td class="location" style="[^"]*">\s*([^<]+)');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_title := substring(v_block from 'miniPrint\(this, ''([^'']*)''');
    v_title := btrim(coalesce(v_title, ''));
    if length(v_title) = 0 then
      v_title := btrim(coalesce(p_query, ''));
    end if;
    if length(v_reg) = 0 and length(v_call) = 0 then continue; end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_loc, 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat ~ '^대출\s*가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 서울교육청 통합도서관: 목록 한 칸이 소장본 한 건
--   checkbox value = "서명///저자///출판사///관코드///제어--ISBN///표지///년도///도서관///자료실///청구기호"
create or replace function private.nw_parse_sen(p_html text, p_query text)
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
  v_lib   text;
  v_room  text;
  v_call  text;
  v_stat  text;
  v_seen  text[] := '{}';
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('class="checkBook"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, 'class="checkBook"');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_val := substring(v_block from 'value="([^"]*)"');
    if v_val is null or length(v_val) = 0 then continue; end if;
    if v_val = any(v_seen) then continue; end if;   -- 목록형·표지형이 같은 책을 두 번 그립니다
    v_seen := v_seen || v_val;

    v_f := string_to_array(v_val, '///');
    if coalesce(array_length(v_f, 1), 0) < 10 then continue; end if;

    v_title := btrim(regexp_replace(
                 replace(replace(v_f[1], '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_lib   := btrim(coalesce(v_f[8], ''));
    v_room  := btrim(coalesce(v_f[9], ''));
    v_call  := btrim(regexp_replace(replace(coalesce(v_f[10], ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_stat := substring(v_block from '자료상태\s*:\s*(.*?)</p>');
    v_stat := regexp_replace(coalesce(v_stat, ''), '<[^>]*>', ' ', 'g');
    v_stat := btrim(regexp_replace(replace(v_stat, '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call,
      'location', btrim(concat_ws(' ', v_lib, v_room)), 'reg_no', '',
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat like '대출가능%')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 인천광역시 통합도서관: JSON(bookList[]) — 한 건이 소장본 한 권
--   loanStatus(대출가능/대출불가) + workingStatus(비치중/대출중/예약중)
create or replace function private.nw_parse_incheon(p_body text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_json  jsonb;
  v_out   jsonb := '[]'::jsonb;
  b       jsonb;
  v_title text;
  v_stat  text;
begin
  if p_body is null or position('"bookList"' in p_body) = 0 then
    return '[]'::jsonb;
  end if;
  begin
    v_json := p_body::jsonb;
  exception when others then
    return '[]'::jsonb;
  end;

  for b in select * from jsonb_array_elements(coalesce(v_json->'bookList', '[]'::jsonb)) loop
    v_title := coalesce(nullif(btrim(coalesce(b->>'originalTitle', '')), ''), coalesce(b->>'title', ''));
    v_title := regexp_replace(coalesce(v_title, ''), '<[^>]*>', '', 'g');
    v_title := btrim(regexp_replace(v_title, '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_stat := case
      when b->>'loanStatus' = '대출가능' then '대출가능'
      when coalesce(b->>'workingStatus', '') in ('대출중', '예약중', '분실', '파손', '정리중') then b->>'workingStatus'
      when coalesce(b->>'loanStatus', '') <> '' then b->>'loanStatus'
      else '대출중'
    end;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title,
      'call_no', coalesce(b->>'callNo', ''),
      'location', btrim(concat_ws(' ', b->>'libName', b->>'shelfLocName')),
      'reg_no', coalesce(b->>'regNo', ''),
      'status', v_stat,
      'available', (b->>'loanStatus' = '대출가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 경기도교육청 통합도서관: 검색결과 루프 한 칸이 소장본 한 건
create or replace function private.nw_parse_goe(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_html  text;
  v_parts text[];
  v_block text;
  v_title text;
  v_call  text;
  v_lib   text;
  v_room  text;
  v_stat  text;
  v_reg   text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('<div id="search-results"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_html  := split_part(p_html, '<div id="search-results"', 2);
  v_parts := string_to_array(v_html, '<div class="row">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_title := substring(v_block from '<span style=''font-weight:600''>([^<]*)</span>');
    if v_title is null then
      v_title := substring(v_block from 'alt="([^"]*)"');
    end if;
    v_title := btrim(regexp_replace(
                 replace(replace(coalesce(v_title, ''), '&amp;', '&'), '&nbsp;', ' '),
                 '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_reg  := btrim(coalesce(substring(v_block from 'keyValue1="([^"]*)"'), ''));
    v_call := substring(v_block from '<span>청구기호</span>\s*:\s*([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_lib  := substring(v_block from '<span>도서관</span>\s*:\s*<span>([^<]*)</span>');
    v_lib  := btrim(regexp_replace(replace(coalesce(v_lib, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_room := substring(v_block from '<span>자료실</span>\s*:\s*([^<]*)');
    v_room := btrim(regexp_replace(replace(coalesce(v_room, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_stat := substring(v_block from '대출가능 여부 \[START\] -->(.*?)<!-- 대출가능 여부');
    v_stat := regexp_replace(coalesce(v_stat, ''), '<[^>]*>', ' ', 'g');
    v_stat := btrim(regexp_replace(replace(v_stat, '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call,
      'location', btrim(concat_ws(' ', v_lib, v_room)), 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat like '대출가능%')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;


-- 광주·전남광주통합특별시교육청 통합도서관: 한 칸(book_area)이 소장본 한 권
--   <p class="tit"><a ..><span>[도서관]</span> 제목</a></p> + 자료위치·청구기호 + 대출가능(비치)
create or replace function private.nw_parse_jge(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_head  text;
  v_title text;
  v_lib   text;
  v_room  text;
  v_call  text;
  v_stat  text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('class="book_area"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<div class="book_area">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_head := substring(v_block from '<p class="tit">(.*?)</p>');
    if v_head is null then continue; end if;

    v_lib := substring(v_head from '<span>\s*\[([^\]]*)\]');
    v_title := regexp_replace(v_head, '<[^>]*>', ' ', 'g');
    v_title := btrim(regexp_replace(replace(replace(v_title, '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_title := btrim(regexp_replace(v_title, '^\[[^\]]*\]\s*', ''));
    if length(v_title) = 0 then continue; end if;

    v_stat := substring(v_block from '<span class=[''"]activity[''"]>([^<]*)');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_room := substring(v_block from '<dt>자료위치</dt>\s*<dd>([^<]*)</dd>');
    v_room := btrim(regexp_replace(replace(coalesce(v_room, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_call := substring(v_block from '<dt>청구기호</dt>\s*<dd>\s*([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call,
      'location', btrim(concat_ws(' ', btrim(coalesce(v_lib, '')), v_room)),
      'reg_no', '',
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat ~ '^대출\s*가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 강남구립·파주시립: 목록 한 칸(dl.bookDataWrap)이 소장본 한 권
--   도서관 / 자료실 / 청구기호 / 등록번호 + <b class="emp3">대출가능[비치중]</b>
create or replace function private.nw_parse_bookstat(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_head  text;
  v_title text;
  v_lib   text;
  v_room  text;
  v_call  text;
  v_reg   text;
  v_stat  text;
  v_seen  text[] := '{}';
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('bookStateBar' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<dl class="bookDataWrap">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_head := substring(v_block from '<dt class="tit">(.*?)</dt>');
    if v_head is null then continue; end if;
    v_title := regexp_replace(v_head, '<[^>]*>', ' ', 'g');
    v_title := btrim(regexp_replace(replace(replace(v_title, '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_title := btrim(regexp_replace(v_title, '^(도서|비도서|전자책|연속간행물)\s+', ''));
    v_title := btrim(regexp_replace(v_title, '^[0-9]{1,3}\.\s*', ''));
    if length(v_title) = 0 then continue; end if;

    v_lib := substring(v_block from '<span>\s*도서관\s*:\s*([^<]*)</span>');
    if v_lib is null then
      -- 남양주처럼 '소장도서관: …' 으로 적는 누리집도 있습니다
      v_lib := substring(v_block from '<span>\s*소장도서관\s*:\s*([^<]*)</span>');
    end if;
    v_lib := btrim(regexp_replace(replace(coalesce(v_lib, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_room := substring(v_block from '<span>\s*자료실\s*:\s*([^<]*)</span>');
    v_room := btrim(regexp_replace(replace(coalesce(v_room, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_call := substring(v_block from '청구기호\s*:\s*([^<]*)');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_reg := substring(v_block from '<span>\s*등록번호\s*:\s*([^<]*)</span>');
    v_reg := btrim(coalesce(v_reg, ''));
    if length(v_reg) > 0 then
      if v_reg = any (v_seen) then continue; end if;
      v_seen := v_seen || v_reg;
    end if;

    v_stat := substring(v_block from '<p class="txt">\s*<b[^>]*>([^<]*)</b>');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call,
      'location', btrim(concat_ws(' ', v_lib, v_room)), 'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat ~ '^대출\s*가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 목록 한 칸(div.bookArea)이 소장본 한 권인 누리집 (중랑구립·용인시립·고양시립·오산시립·서대문구립)
--   제목(book_name) / 청구기호(분류번호-저자기호) / 소장 위치(info03 또는 소장도서관·소장위치) / 대출 상태
--   한 칸은 </li> 에서 끝납니다. 페이지 끝의 footer·script 까지 딸려 오지 않게 그 지점에서 자릅니다.
create or replace function private.nw_parse_jnet(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_head  text;
  v_kor   text;
  v_title text;
  v_loc   text;
  v_room  text;
  v_call  text;
  v_stat  text;
  v_seen  text[] := '{}';
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
  k int;
begin
  if p_html is null or position('class="bookArea"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<div class="bookArea">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];
    k := position('</li>' in v_block);
    if k > 0 then v_block := left(v_block, k - 1); end if;

    v_head := substring(v_block from 'class="book_name"[^>]*>(.*?)</a>');
    if v_head is null then continue; end if;
    -- 제목: 고양·서대문처럼 책 이름 칸이 <p class="kor on"><a … title="불편한 편의점"> 로
    --   사이트가 정리해 둔 제목을 함께 주는 곳은 그 값을 먼저 씁니다.
    --   (용인·오산·중랑은 책 이름 칸 안 첫 title 이 '팝업열림'·'상호대차신청' 같은 버튼 이름이라
    --    그냥 첫 title 을 쓰면 제목이 통째로 버튼 이름이 됩니다. 그래서 <p> 안의 <a> 로 좁혀 봅니다.)
    v_title := substring(v_block from 'class="book_name"[^>]*>[[:space:]]*<p[^>]*>[[:space:]]*<a[^>]*title="([^"]*)"');
    if v_title ~ '^(팝업열림|새창열림|위치출력|도서예약신청|상호대차|상세보기|선택)' then
      v_title := null;
    end if;
    if v_title is null then
      v_kor   := substring(v_head from '<span class="kor on">(.*?)</span>');
      v_title := coalesce(v_kor, v_head);
    end if;
    v_title := regexp_replace(v_title, '<[^>]*>', ' ', 'g');
    v_title := btrim(regexp_replace(replace(replace(v_title, '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_title := btrim(regexp_replace(v_title, '^(도서|비도서|전자책|연속간행물|단행본)\s+', ''));
    v_title := btrim(regexp_replace(v_title, '^[0-9]{1,3}\.\s*', ''));
    if length(v_title) = 0 then continue; end if;

    -- 청구기호: 출판사·발행년도 칸(info02) 안에서 '분류번호-저자기호' 꼴의 첫 값을 씁니다
    v_room := substring(v_block from 'info02[^>]*>(.*?)(info03|bookBtnWrap|bookDetailInfo|</li>)');
    if v_room is null then
      v_room := substring(v_block from '<div class="book_info(.*?)(info03|bookBtnWrap|bookDetailInfo|</li>)');
    end if;
    if v_room is null then v_room := v_block; end if;
    v_call := substring(v_room from '([0-9]{2,3}(\.[0-9]{1,3})?-[^<>[:space:]]{1,20})');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_room := null;

    -- 소장 위치: 오산처럼 '소장도서관·소장위치'로 나뉜 곳과 info03 한 칸인 곳을 함께 받습니다
    if position('소장도서관' in v_block) > 0 then
      v_loc := substring(v_block from '소장도서관:\s*</span>\s*([^<]*)');
      v_room := substring(v_block from '소장위치:\s*</span>\s*([^<]*)');
      v_loc := regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '\s+', ' ', 'g');
      v_room := regexp_replace(replace(coalesce(v_room, ''), '&nbsp;', ' '), '\s+', ' ', 'g');
      v_loc := btrim(v_loc || ' ' || v_room);
    else
      v_loc := substring(v_block from 'info03[^>]*>\s*<p class="kor on">(.*?)</p>');
      if v_loc is null then
        v_loc := substring(v_block from 'info03[^>]*>(.*?)(</div>|<div class="book|<div class="bookBtnWrap|<div class="bookDetailInfo)');
      end if;
      v_loc := regexp_replace(replace(coalesce(v_loc, ''), '&nbsp;', ' '), '<[^>]*>', ' ', 'g');
      v_loc := btrim(regexp_replace(v_loc, '\s+', ' ', 'g'));
    end if;

    -- 대출 상태: <div class="status"> · <span class="status"> · sRent1/2 순서로 봅니다
    v_stat := substring(v_block from '<div class="status[^"]*">\s*<p>\s*([^<]*)');
    if v_stat is null then
      v_stat := substring(v_block from '<span class="status">\s*<strong>\s*([^<]*)');
    end if;
    if v_stat is null then
      if position('sRent1' in v_block) > 0 then
        v_stat := '대출가능';
      elsif position('sRent2' in v_block) > 0 then
        v_stat := '대출불가';
      end if;
    end if;
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    -- 같은 소장본(청구기호+자료실)이 두 번 나오면 한 번만 보여 줍니다
    if length(v_call) + length(v_loc) > 0 then
      if v_call || '|' || v_loc = any (v_seen) then continue; end if;
      v_seen := v_seen || (v_call || '|' || v_loc);
    end if;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_loc, 'reg_no', '',
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat ~ '^대출\s*가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;
drop function if exists private.nw_parse_jungnang(text, text);

-- 경북교육청 통합도서관 1단계: 통합검색 목록 한 줄 = 한 도서관의 소장본
--   제목 / 소속도서관 / 청구기호 / vLoca(소장처)·vCtrl(서지키)
create or replace function private.nw_parse_gbelib_list(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_head  text;
  v_title text;
  v_lib   text;
  v_call  text;
  v_loca  text;
  v_ctrl  text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('class="name goDetail"' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<div class="row">');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_head := substring(v_block from 'class="name goDetail">(.*?)</a>');
    if v_head is null then continue; end if;
    v_title := regexp_replace(v_head, '<[^>]*>', ' ', 'g');
    v_title := btrim(regexp_replace(replace(replace(v_title, '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_loca := substring(v_block from 'vLoca="([0-9]+)"');
    v_ctrl := substring(v_block from 'vCtrl="([0-9]+)"');
    if v_loca is null or v_ctrl is null then continue; end if;

    v_lib := substring(v_block from '<p>\s*([^<]*도서관)\s*</p>');
    v_lib := btrim(coalesce(v_lib, ''));

    v_call := substring(v_block from '<span>\[([^\]]*)\]</span>');
    v_call := btrim(regexp_replace(replace(coalesce(v_call, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title, 'call_no', v_call, 'location', v_lib, 'loc', v_lib,
      'vLoca', v_loca, 'vCtrl', v_ctrl, 'reg_no', '',
      'status', '대출가능여부 확인 중', 'available', false));
    if jsonb_array_length(v_out) >= 10 then exit; end if;
  end loop;

  return v_out;
end;
$$;

-- 경북교육청 통합도서관 2단계: 소장 상세 표
--   No. / 소장위치 / 서가명 / 청구기호 / 등록정보 / 상태
create or replace function private.nw_parse_gbelib_detail(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_cells text[];
  v_loc   text;
  v_call  text;
  v_reg   text;
  v_stat  text;
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('소장위치' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<tr>');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];
    if position('<th' in v_block) > 0 then continue; end if;

    v_cells := array(
      select btrim(regexp_replace(replace(m[1], '&nbsp;', ' '), '<[^>]*>', ' ', 'g'))
        from regexp_matches(v_block, '<td[^>]*>([^<]*)</td>', 'g') as t(m)
    );
    if coalesce(array_length(v_cells, 1), 0) < 6 then continue; end if;

    v_loc  := btrim(regexp_replace(concat_ws(' ', v_cells[2], v_cells[3]), '\s+', ' ', 'g'));
    v_call := btrim(regexp_replace(v_cells[4], '\s+', ' ', 'g'));
    v_reg  := btrim(v_cells[5]);
    v_stat := btrim(regexp_replace(v_cells[6], '\s+', ' ', 'g'));
    if length(v_stat) = 0 then v_stat := '대출중'; end if;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', btrim(coalesce(p_query, '')), 'call_no', v_call, 'location', v_loc,
      'reg_no', v_reg, 'status', v_stat, 'available', (v_stat ~ '^대출\s*가능')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;

revoke all on function private.nw_parse_seoul_brief(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_seoul_detail(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_sen(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_incheon(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_goe(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_jge(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_bookstat(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_jnet(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_gbelib_list(text, text) from public, anon, authenticated;
revoke all on function private.nw_parse_gbelib_detail(text, text) from public, anon, authenticated;

-- 군포시립도서관: JSON 검색 결과를 소장본 목록으로 바꿉니다.
--   data.list[] 한 줄 = 한 지점의 소장본 한 권
--     titleStatement  제목 ('불편한 편의점: 북투어' 처럼 판본 표시가 붙어 옵니다)
--     branchVolumes[] { name: 지점 이름, volume: 청구기호, cState: 대출가능/대출중/관내열람/예약선반 … }
--   전자책처럼 branchVolumes 가 빈 줄은 건넙니다.
create or replace function private.nw_parse_gunpo(p_body text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_json  jsonb;
  v_list  jsonb;
  v_row   jsonb;
  v_bv    jsonb;
  v_title text;
  v_loc   text;
  v_call  text;
  v_stat  text;
  v_key   text;
  v_seen  text[] := '{}';
  v_out   jsonb := '[]'::jsonb;
begin
  if p_body is null or length(btrim(p_body)) = 0 then
    return '[]'::jsonb;
  end if;

  begin
    v_json := btrim(p_body)::jsonb;
  exception when others then
    return '[]'::jsonb;
  end;

  v_list := v_json #> '{data,list}';
  if v_list is null or jsonb_typeof(v_list) <> 'array' then
    return '[]'::jsonb;
  end if;

  for v_row in select t.x from jsonb_array_elements(v_list) as t(x) loop
    v_title := btrim(regexp_replace(replace(coalesce(v_row->>'titleStatement', ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    -- 소장 지점(branchVolumes)이 없는 줄(전자책 등)은 건넙니다.
    if jsonb_typeof(v_row->'branchVolumes') = 'array' then
      for v_bv in select b.x
                    from jsonb_array_elements(v_row->'branchVolumes') as b(x) loop
        v_loc  := btrim(regexp_replace(coalesce(v_bv->>'name', ''), '\s+', ' ', 'g'));
        v_call := btrim(regexp_replace(coalesce(v_bv->>'volume', ''), '\s+', ' ', 'g'));
        v_stat := btrim(regexp_replace(coalesce(v_bv->>'cState', ''), '\s+', ' ', 'g'));
        if length(v_loc) = 0 and length(v_stat) = 0 then continue; end if;

        v_key := v_title || '|' || v_loc || '|' || v_call;
        if v_key = any (v_seen) then continue; end if;
        v_seen := v_seen || v_key;

        v_out := v_out || jsonb_build_array(jsonb_build_object(
          'title', v_title,
          'call_no', v_call,
          'location', v_loc,
          'reg_no', '',
          'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
          'available', (v_stat ~ '^대출\s*가능')));
        if jsonb_array_length(v_out) >= 20 then exit; end if;
      end loop;
    end if;
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;
revoke all on function private.nw_parse_gunpo(text, text) from public, anon, authenticated;

-- 원주시립도서관처럼 한 칸(article.book)이 소장본 한 권인 누리집 -------------------
--   <div class="bookData" data-title / data-call-no / data-shelf-loc-name / data-reg-no> 와
--   <p class="lib_name">도서관명 <strong class="loan_y|loan_n">대출가능(비치중)</strong>
create or replace function private.nw_parse_khub(p_html text, p_query text)
returns jsonb
language plpgsql
immutable
as $$
declare
  v_parts text[];
  v_block text;
  v_title text;
  v_lib   text;
  v_room  text;
  v_call  text;
  v_reg   text;
  v_stat  text;
  v_seen  text[] := '{}';
  v_out   jsonb := '[]'::jsonb;
  i int;
  n int;
begin
  if p_html is null or position('data-call-no' in p_html) = 0 then
    return '[]'::jsonb;
  end if;

  v_parts := string_to_array(p_html, '<article class="book');
  n := coalesce(array_length(v_parts, 1), 0);

  for i in 2 .. n loop
    v_block := v_parts[i];

    v_title := substring(v_block from 'data-title="([^"]*)"');
    if v_title is null then
      v_title := substring(v_block from '<span class="title">(.*?)</span>');
      v_title := regexp_replace(coalesce(v_title, ''), '<[^>]*>', ' ', 'g');
    end if;
    v_title := btrim(regexp_replace(replace(replace(coalesce(v_title, ''), '&amp;', '&'), '&nbsp;', ' '), '\s+', ' ', 'g'));
    if length(v_title) = 0 then continue; end if;

    v_call := btrim(regexp_replace(replace(coalesce(substring(v_block from 'data-call-no="([^"]*)"'), ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_room := btrim(regexp_replace(replace(coalesce(substring(v_block from 'data-shelf-loc-name="([^"]*)"'), ''), '&nbsp;', ' '), '\s+', ' ', 'g'));
    v_reg  := btrim(coalesce(substring(v_block from 'data-reg-no="([^"]*)"'), ''));

    v_lib := substring(v_block from '<p class="lib_name">\s*([^<]*)<');
    v_lib := btrim(regexp_replace(replace(coalesce(v_lib, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    v_stat := substring(v_block from '<strong class="loan_[yn]">\s*([^<]*)<');
    v_stat := btrim(regexp_replace(replace(coalesce(v_stat, ''), '&nbsp;', ' '), '\s+', ' ', 'g'));

    if length(v_reg) > 0 then
      if v_reg = any (v_seen) then continue; end if;
      v_seen := v_seen || v_reg;
    end if;

    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'title', v_title,
      'call_no', v_call,
      'location', btrim(concat_ws(' ', v_lib, v_room)),
      'reg_no', v_reg,
      'status', case when length(v_stat) = 0 then '대출중' else v_stat end,
      'available', (v_stat ~ '^(대출\\s*가능|비치\\s*중)')));
    if jsonb_array_length(v_out) >= 20 then exit; end if;
  end loop;

  return v_out;
end;
$$;
revoke all on function private.nw_parse_khub(text, text) from public, anon, authenticated;

-- 제목 비교 도우미 ---------------------------------------------------------
--   같은 책도 누리집마다 '[큰글자책] 채식주의자', '(The) Vegetarian / 채식주의자',
--   '채식주의자 : 한강 장편소설', '불편한 편의점. 2' 처럼 다르게 적혀 옵니다.
--   괄호 묶음과 머리 표시(단행본·1.)를 지우고 '일부러 나눈 마디'로 견주려고,
--   괄호를 지운 글자를 정규화한 값을 씁니다.
create or replace function private.nw_title_core(p_text text)
returns text
language sql
immutable
as $$
  select private.nw_norm(
           regexp_replace(
             regexp_replace(
               regexp_replace(coalesce(p_text, ''),
                              '[\(\[\{（〔【][^\)\]\}）〕】]*[\)\]\}）〕】]', ' ', 'g'),
               '^[[:space:]]*[0-9]{1,3}[.)][[:space:]]*', ''),
             '^[[:space:]]*(도서|비도서|전자책|연속간행물|단행본)[[:space:]]+', ''));
$$;
revoke all on function private.nw_title_core(text) from public, anon, authenticated;

-- 같은 책인가?  0 = 같은 책, 1 = 같은 책의 다른 판본(큰글자책·2권 …), null = 다른 책
--   ':' '/' ';' '|' 로 나눈 마디 하나가 검색어와 같으면 같은 책입니다.
--   마디가 검색어로 시작하고(또는 그 반대) 남는 꼬리가 판본 표시뿐이어도 같은 책입니다.
--   '모순의 제국'(꼬리 '의제국') · '모순수업'(꼬리 '수업') · '무민은 채식주의자'는 다른 책입니다.
create or replace function private.nw_title_tier(p_title text, p_query text)
returns int
language sql
immutable
as $$
  with q as (
    select private.nw_title_core(p_query) as v_q
  ), t as (
    select private.nw_norm(s.seg) as v_ts
      from regexp_split_to_table(
             regexp_replace(
               regexp_replace(
                 regexp_replace(coalesce(p_title, ''),
                                '[\(\[\{（〔【][^\)\]\}）〕】]*[\)\]\}）〕】]', ' ', 'g'),
                 '^[[:space:]]*[0-9]{1,3}[.)][[:space:]]*', ''),
               '^[[:space:]]*(도서|비도서|전자책|연속간행물|단행본)[[:space:]]+', ''),
             '[:;/|｜：]') as s(seg)
  )
  select case
           when length(q.v_q) = 0 then 0
           when exists (select 1 from t
                         where length(t.v_ts) > 0 and t.v_ts = q.v_q) then 0
           when exists (select 1
                          from t
                         where length(t.v_ts) > 0
                           and ((left(t.v_ts, length(q.v_q)) = q.v_q
                                 and substr(t.v_ts, length(q.v_q) + 1) ~ tail.v_re)
                             or (left(q.v_q, length(t.v_ts)) = t.v_ts
                                 and substr(q.v_q, length(t.v_ts) + 1) ~ tail.v_re))) then 1
           else null
         end
    from q, (
      -- 남는 꼬리가 판본·권차 표시뿐이면 같은 책: 2 · 3권 · 상/하 · 큰글자책 · 김호연 장편소설 …
      select '^([0-9]{1,3}(권|부)?|상|중|하|'
             || '큰글자책|큰글자도서|큰글자판|큰글자|큰글씨|큰활자본|큰활자|'
             || '대활자본|양장본|양장|반양장|개정신판|개정판|개정|증보판|증보|'
             || '합본|완역판|완역|특별판|기념판|한정판|보급판|전자책|오디오북|'
             || '[가-힣]{2,5}(장편|연작)소설)*$' as v_re
    ) as tail;
$$;
revoke all on function private.nw_title_tier(text, text) from public, anon, authenticated;

-- 검색어와 제목이 같은 책일 때만 남깁니다(다른 책 걸러내기)
--   예전에는 '검색어 ⊂ 제목'이면 통과시켜서, 「모순」을 찾을 때 「모순의 제국」·「모순수업」·
--   「코로나19, 자본주의의 모순이 낳은 재난」의 청구기호까지 《모순》 소장본처럼 보였습니다.
--   이제는 제목 마디가 검색어와 같거나(판본 표시만 뒤에 붙은) 같은 책만 남깁니다.
--   같은 책의 다른 판본([큰글자책] 채식주의자 · (The) Vegetarian/채식주의자 · 불편한 편의점 2)은
--   그대로 남습니다.
create or replace function private.nw_filter_by_title(p_items jsonb, p_query text)
returns jsonb
language sql
immutable
as $$
  select coalesce(jsonb_agg(x order by ord), '[]'::jsonb)
    from (
      select x, ord
        from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) with ordinality as t(x, ord)
       where private.nw_title_tier(x->>'title', p_query) is not null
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
  v_lname  text;
  v_call   jsonb;
  v_url    text;
  v_hdrs   jsonb;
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
    v_lname := btrim(coalesce(v_item->>'lib_name', ''));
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

    v_call := private.nw_lib_call(v_lib, v_q);
    if v_call is null then
      v_cached := v_cached || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', 'no_url'));
      continue;
    end if;
    v_url  := v_call->>'url';
    v_hdrs := jsonb_build_object(
      'User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
      'Accept-Language', 'ko-KR,ko;q=0.9',
      'Accept-Encoding', 'identity',
      'Content-Type', 'application/json'
    );

    begin
      if v_call->>'m' = 'POST' then
        -- 본문 없이 주소에 검색어를 실어 보냅니다 (인천 통합도서관)
        v_id := net.http_post(v_url, '{}'::jsonb, '{}'::jsonb, v_hdrs, 20000);
      else
        v_id := net.http_get(v_url, '{}'::jsonb, v_hdrs, 20000);
      end if;
    exception when others then
      v_cached := v_cached || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', SQLERRM));
      continue;
    end;

    insert into private.nw_lib_jobs (request_id, lib_key, k, query, lib_name)
    values (v_id, v_lib, v_key, lower(v_q), v_lname)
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
  v_jkey   text;
  v_lib    text;
  v_lname  text;
  v_q      text;
  v_stage  int;
  v_body   text;
  v_code   int;
  v_items  jsonb;
  v_pick   jsonb;
  v_url    text;
  v_id2    bigint;
  v_hdrs   jsonb;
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

    v_q := ''; v_stage := 1; v_jkey := ''; v_lname := '';
    select j.query, coalesce(j.stage, 1), j.k, coalesce(j.lib_name, '')
      into v_q, v_stage, v_jkey, v_lname
      from private.nw_lib_jobs j where j.request_id = v_id;
    v_q    := coalesce(v_q, '');
    v_stage := coalesce(v_stage, 1);
    v_lname := coalesce(v_lname, '');
    if length(coalesce(v_key, '')) = 0 then v_key := coalesce(v_jkey, ''); end if;

    -- 서울도서관 1단계(검색 목록) → 가장 잘 맞는 책의 소장 상세를 한 번 더 받아옵니다
    if v_lib = 'seoul' and v_stage = 1 then
      v_items := private.nw_parse_seoul_brief(v_body, v_q);
      v_items := private.nw_filter_by_title(v_items, v_q);

      if jsonb_array_length(v_items) = 0 then
        delete from net._http_response where id = v_id;
        delete from private.nw_lib_jobs where request_id = v_id;
        if coalesce(v_code, 0) = 200 and length(v_q) > 0 then
          insert into private.nw_lib_cache (lib_key, query, items, created_at)
          values (v_lib, v_q, '[]'::jsonb, now())
          on conflict (lib_key, query) do update
            set items = excluded.items, created_at = now();
        end if;
        v_done := v_done || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', null));
        continue;
      end if;

      select t.x into v_pick
        from jsonb_array_elements(v_items) as t(x)
       order by (case when position('전자책' in (t.x->>'title')) > 0 then 1 else 0 end),
                length(t.x->>'title')
       limit 1;

      v_url  := 'https://lib.seoul.go.kr/search/detail/' || (v_pick->>'ctrl');
      v_hdrs := jsonb_build_object(
        'User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'Accept-Language', 'ko-KR,ko;q=0.9',
        'Accept-Encoding', 'identity',
        'Referer', 'https://lib.seoul.go.kr/main/searchBrief'
      );
      begin
        v_id2 := net.http_get(v_url, '{}'::jsonb, v_hdrs, 20000);
      exception when others then
        v_id2 := null;
      end;

      delete from net._http_response where id = v_id;
      delete from private.nw_lib_jobs where request_id = v_id;

      if v_id2 is null then
        v_done := v_done || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', 'detail_fail'));
        continue;
      end if;

      insert into private.nw_lib_jobs (request_id, lib_key, k, query, stage, lib_name)
      values (v_id2, v_lib, v_key, v_q, 2, v_lname)
      on conflict (request_id) do nothing;

      v_wait := v_wait || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'id', v_id2));
      continue;
    end if;

    -- 경북교육청 통합도서관 1단계(목록) → 고른 도서관의 소장 상세를 한 번 더 받아옵니다
    if v_lib = 'gbelib' and v_stage = 1 then
      v_items := private.nw_parse_gbelib_list(v_body, v_q);
      v_items := private.nw_filter_by_title(v_items, v_q);

      if jsonb_array_length(v_items) = 0 then
        delete from net._http_response where id = v_id;
        delete from private.nw_lib_jobs where request_id = v_id;
        if coalesce(v_code, 0) = 200 and length(v_q) > 0 then
          insert into private.nw_lib_cache (lib_key, query, items, created_at)
          values (v_lib, v_q, '[]'::jsonb, now())
          on conflict (lib_key, query) do update
            set items = excluded.items, created_at = now();
        end if;
        v_done := v_done || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', null));
        continue;
      end if;

      select t.x into v_pick
        from jsonb_array_elements(v_items) as t(x)
       order by (case when length(private.nw_norm(v_lname)) > 0
                       and position(private.nw_norm(v_lname) in private.nw_norm(t.x->>'loc')) > 0
                      then 0 else 1 end),
                (case when private.nw_norm(t.x->>'title') = private.nw_norm(v_q) then 0 else 1 end),
                length(t.x->>'title')
       limit 1;

      v_url  := 'https://www.gbelib.kr/gbelib/intro/search/index_detail.do?vLoca='
             || (v_pick->>'vLoca') || '&vCtrl=' || (v_pick->>'vCtrl');
      v_hdrs := jsonb_build_object(
        'User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'Accept-Language', 'ko-KR,ko;q=0.9',
        'Accept-Encoding', 'identity',
        'X-Requested-With', 'XMLHttpRequest',
        'Referer', 'https://www.gbelib.kr/gbelib/intro/totalSearch/index.do?menu_idx=150'
      );
      begin
        v_id2 := net.http_get(v_url, '{}'::jsonb, v_hdrs, 20000);
      exception when others then
        v_id2 := null;
      end;

      delete from net._http_response where id = v_id;
      delete from private.nw_lib_jobs where request_id = v_id;

      if v_id2 is null then
        v_done := v_done || jsonb_build_array(jsonb_build_object(
          'key', v_key, 'lib', v_lib, 'copies', '[]'::jsonb, 'error', 'detail_fail'));
        continue;
      end if;

      insert into private.nw_lib_jobs (request_id, lib_key, k, query, stage, lib_name)
      values (v_id2, v_lib, v_key, v_q, 2, coalesce(v_pick->>'loc', ''))
      on conflict (request_id) do nothing;

      v_wait := v_wait || jsonb_build_array(jsonb_build_object(
        'key', v_key, 'lib', v_lib, 'id', v_id2));
      continue;
    end if;

    v_items := case
      when v_lib = 'seoul'                             then private.nw_parse_seoul_detail(v_body, v_q)
      when v_lib = 'sen' or v_lib like 'sen:%'         then private.nw_parse_sen(v_body, v_q)
      when v_lib = 'incheon' or v_lib like 'incheon:%' then private.nw_parse_incheon(v_body, v_q)
      when v_lib = 'goe' or v_lib like 'goe:%'         then private.nw_parse_goe(v_body, v_q)
      when v_lib in ('daegu-beomeo', 'daegu-suseong')  then private.nw_parse_daegu(v_body, v_q)
      when v_lib like 'daegu:%'                        then private.nw_parse_daegu(v_body, v_q)
      when v_lib = 'busan'                             then private.nw_parse_busan(v_body, v_q)
      when v_lib = 'ulsan'                             then private.nw_parse_ulsan(v_body, v_q)
      when v_lib = 'daejeon'                           then private.nw_parse_daejeon(v_body, v_q)
      when v_lib = 'jeju'                              then private.nw_parse_jeju(v_body, v_q)
      when v_lib = 'cne'                               then private.nw_parse_cne(v_body, v_q)
      when v_lib = 'jge'                               then private.nw_parse_jge(v_body, v_q)
      when v_lib in ('gn', 'paju', 'snlib', 'mapo', 'pocheon', 'yslib', 'yeoncheon')
                                                      then private.nw_parse_bookstat(v_body, v_q)
      when v_lib in ('jungnang', 'yongin', 'goyang', 'osan', 'sdm')
                                                      then private.nw_parse_jnet(v_body, v_q)
      when v_lib = 'gunpo' or v_lib like 'gunpo:%'    then private.nw_parse_gunpo(v_body, v_q)
      when v_lib like 'pyxis:%'                       then private.nw_parse_gunpo(v_body, v_q)
      when v_lib like 'yangju:%' or v_lib like 'namyangju:%'
                                                      then private.nw_parse_bookstat(v_body, v_q)
      when v_lib = 'wonju'                            then private.nw_parse_khub(v_body, v_q)
      when v_lib = 'gbelib'                            then private.nw_parse_gbelib_detail(v_body, v_q)
      else '[]'::jsonb
    end;

    -- 경북 소장 상세에는 자료실만 있어서, 어느 도서관 소장본인지 이름을 앞에 붙여 줍니다
    if v_lib = 'gbelib' and length(v_lname) > 0 then
      v_items := (
        select coalesce(jsonb_agg(jsonb_set(x, '{location}',
                 to_jsonb(btrim(v_lname || ' ' || coalesce(x->>'location', ''))))), '[]'::jsonb)
          from jsonb_array_elements(v_items) as x
      );
    end if;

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
