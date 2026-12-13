(function () {
  'use strict';

  window.__fbReady = false;
  window.addEventListener('error', function (e) {
    window.__fbLastError = String((e && e.message) || e);
  });

  /* ============================================================
     1. 설정 — 서버는 '알라딘 표지 검색'과 '도서관 대출 조회'만 대신 해 줍니다.
        (비밀번호 없음 · 기존 가족 책장(family) 데이터는 건드리지 않음)
     ============================================================ */
  var CONFIG = {
    SUPABASE_URL: 'https://tuejokazctxejnpjmwwt.supabase.co',
    SUPABASE_ANON_KEY: 'sb_publishable_bjAGvM3zPJvP1xX1dU2QnA_k5HhXIVy'
  };

  /* 이 기기에만 저장하는 열쇠 — 다른 사람과 섞이지 않습니다 */
  var KEYS = {
    books: 'lb.v1.books',
    wish: 'lb.v1.wishlist',
    libsFav: 'lb.v1.libFavs',
    seeded: 'lb.v1.seeded',
    sort: 'lb.v1.sort',
    wishSort: 'lb.v1.wishSort',
    tab: 'lb.v1.tab'
  };

  /* 지원 도서관 — built:true 인 곳만 실시간 조회가 됩니다. */
  var LIBS = [
    { key: 'seoul',    region: '서울', name: '서울도서관', built: true,
      note: '책마다 소장 상세를 한 번 더 받아 와서 조금 느릴 수 있어요.',
      site: 'https://lib.seoul.go.kr/main/searchBrief?st=KWRD&si=TOTAL&sts=Y&searchType=&q=' },
    { key: 'sen',      region: '서울', name: '서울특별시교육청 통합도서관 · 23곳', built: true,
      note: '정독·남산·종로·송파·양천 등 서울교육청 도서관 23곳을 함께 찾아요.',
      site: 'https://lib.sen.go.kr/lib/intro/search/index.do?menu_idx=40&editMode=normal&search_type=titlecollquery&officeNm=%EC%A0%84%EC%B2%B4&mainSearchType=on&search_text=' },
    { key: 'busan',  region: '부산', name: '부산도서관 · 시립 통합', built: true,
      site: 'https://library.busan.go.kr/busanlibrary/intro/search/index.do?menu_idx=9&booktype=BOOK&search_text=' },
    { key: 'incheon',  region: '인천', name: '인천광역시 통합도서관 · 8곳', built: true,
      engine: 'incheon',
      note: '인천·청라국제·청라호수·영종하늘·마전·송도국제기구 등 8곳을 함께 찾아요.',
      site: 'https://www.incheonlib.go.kr/itg/sch/ssch/list.do?mnidx=664&searchKeyword=' },
    { key: 'daegu-beomeo',  region: '대구',   name: '범어도서관', built: true,
      note: '도서관 서버가 느릴 때는 조회가 시간 초과될 수 있어요.',
      site: 'https://library.daegu.go.kr/beomeo/intro/search/index.do?menu_idx=9&booktype=BOOK&title=' },
    { key: 'daegu-suseong', region: '대구',   name: '수성도서관', built: true,
      site: 'https://library.daegu.go.kr/suseong/intro/search/index.do?menu_idx=9&booktype=BOOK&title=' },
    { key: 'daejeon', region: '대전', name: '대전공공도서관 · 시 전체', built: false,
      note: '사이트가 봇 확인용 리디렉션을 걸어 서버 자동 조회가 막혀 있어요. 사이트에서 직접 확인해 주세요.',
      site: 'https://www.u-library.kr/search/tot/result?st=KWRD&si=TOTAL&lmt0=TOTAL&searchType=tot&q=' },
    { key: 'gwangju',  region: '광주·전남', name: '광주통합도서관(교육청)', built: false,
      site: 'https://lib.jge.go.kr/main/site/search/bookSearch.do?search_txt=' },
    { key: 'ulsan',  region: '울산', name: '울산도서관 포털 · 시 전체', built: true,
      note: '청구기호·소장처는 나오고, 대출가능 여부는 도서관에 문의로 표시될 수 있어요.',
      site: 'https://library.ulsan.go.kr/lib/lib/unit/search/localList.do?searchword=' },
    { key: 'sejong',   region: '세종', name: '세종시립도서관', built: false,
      site: 'https://lib.sejong.go.kr/' },
    { key: 'gyeonggi', region: '경기', name: '경기도교육청 통합도서관 · 11곳', built: true,
      engine: 'goe',
      site: 'https://lib.goe.go.kr/lib/intro/search/index.do?menu_idx=10&search_text=' },
    { key: 'gyeongnam', region: '경남', name: '경남교육청 통합도서관', built: false,
      site: 'https://lib.gne.go.kr/' },
    { key: 'gyeongbuk', region: '경북', name: '경북도서관', built: false,
      site: 'https://www.gb.go.kr/lib/main.tc' },
    { key: 'cne',    region: '충남', name: '충청남도교육청 통합도서관', built: true,
      site: 'https://lib.cne.go.kr/api/srch/bookSearch.do?menuId=MNU_0000000000000031&searchTxt=' },
    { key: 'jge',    region: '광주', name: '전남광주통합특별시교육청 통합도서관 · 6곳', built: true,
      engine: 'jge',
      note: '중앙·금호·학생교육문화회관·송정다가치·최상준 등 6곳을 함께 찾아요.',
      site: 'https://lib.jge.go.kr/main/site/search/bookSearch.do?search_txt=' },
    { key: 'gn',     region: '서울', name: '강남구립도서관 · 14곳', built: true,
      engine: 'gn',
      note: '대치·역삼·논현·못골·청담 등 강남구립 도서관을 함께 찾아요.',
      site: 'https://library.gangnam.go.kr/intro/index.do' },
    { key: 'jungnang', region: '서울', name: '중랑구립도서관 · 6곳', built: true,
      engine: 'jungnang',
      note: '동네 작은도서관 소장본까지 함께 나와요.',
      site: 'https://jungnanglib.seoul.kr/intro/index.do' },
    { key: 'junggu', region: '서울', name: '중구립도서관 · 7곳', built: false,
      note: '누리집 인증서 문제로 서버가 대신 읽지 못해요. 아래 사이트에서 직접 확인해 주세요.',
      site: 'https://www.junggulib.or.kr/index.do' },
    { key: 'paju',   region: '경기', name: '파주시립도서관 · 18곳', built: true,
      engine: 'paju',
      note: '중앙·가람·교하·한울 등 파주시립 도서관을 함께 찾아요.',
      site: 'https://lib.paju.go.kr/jalib/index.do' },
    { key: 'gbelib', region: '경북', name: '경상북도교육청 통합도서관 · 25곳', built: true,
      engine: 'gbelib',
      note: '책마다 소장 상세를 한 번 더 받아 와서 조금 느릴 수 있어요. 고른 도서관에 없으면 다른 경북교육청 도서관 소장본이 나올 수 있어요.',
      site: 'https://www.gbelib.kr/gbelib/intro/totalSearch/index.do?menu_idx=150&search_text=' },
    { key: 'snlib', region: '경기', name: '성남시립도서관 · 18곳', built: true,
      engine: 'snlib', site: 'https://www.snlib.go.kr/intro/index.do' },
    { key: 'yongin', region: '경기', name: '용인시립도서관 · 19곳', built: true,
      engine: 'yongin', site: 'https://lib.yongin.go.kr/intro/index.do' },
    { key: 'goyang', region: '경기', name: '고양시립도서관 · 18곳', built: true,
      engine: 'goyang', site: 'https://www.goyanglib.or.kr/center/index.do' },
    { key: 'osan', region: '경기', name: '오산시립도서관 · 7곳', built: true,
      engine: 'osan', site: 'https://osanlibrary.go.kr/intro/index.do' },
    { key: 'pocheon', region: '경기', name: '포천시립도서관 · 7곳', built: true,
      engine: 'pocheon', site: 'https://lib.pocheon.go.kr/intro/index.do' },
    { key: 'gunpo', region: '경기', name: '군포시립도서관 · 시 전체', built: true,
      engine: 'gunpo',
      note: '중앙·산본·당동·대야·부곡·어린이도서관과 동네 작은도서관 소장본을 함께 찾아요.',
      site: 'https://www.gunpolib.go.kr/#/search/si?all=1%7Ck%7Ca%7C' },
    { key: 'yeoncheon', region: '경기', name: '연천군립도서관 · 2곳', built: false,
      note: '누리집이 서버 자동 조회를 막아 두어 앱에서 바로 찾지 못해요.',
      site: 'https://library.yeoncheon.go.kr/menu/10039/program/30005/searchResultList.do?searchType=SIMPLE&searchKey=TITLE&searchCategory=BOOK&viewType=LIST&searchPubFormCode=MO&currentPageNo=1&searchDisplay=20&searchManageCode=ALL&searchKeyword=' },
    { key: 'mapo', region: '서울', name: '마포구립도서관 · 6곳', built: true,
      engine: 'mapo', site: 'https://mplib.mapo.go.kr/mcl/index.do' },
    { key: 'yslib', region: '서울', name: '용산구립도서관 · 2곳', built: true,
      engine: 'yslib', site: 'https://www.yslibrary.or.kr/dream/index.do' },
    { key: 'sdm', region: '서울', name: '서대문구립도서관 · 3곳', built: false,
      note: '누리집이 서버 자동 조회를 막아 두어 앱에서 바로 찾지 못해요.',
      site: 'https://lib.sdm.or.kr/sdmlib/program/searchResultList.do?searchType=SIMPLE&searchCategory=BOOK&searchKey=TITLE&searchSort=KEY&searchOrder=DESC&searchRecordCount=20&searchBookClass=ALL&currentPageNo=1&viewStatus=TEXT&preSearchKey=TITLE&reSearchYn=N&searchLibraryArr=&searchRoom=&searchKeyword=' },
    { key: 'jeonbuk',  region: '전북', name: '전북특별자치도교육청 통합도서관', built: false,
      site: 'https://lib.jbe.go.kr/' },
    { key: 'chungbuk', region: '충북', name: '충청북도교육청도서관', built: false,
      site: 'https://lib.cbe.go.kr/srch/smart2.do?cmd=SEARCH&searchWrd=' },
    { key: 'gangwon',  region: '강원', name: '강원특별자치도교육청 통합도서관', built: false,
      site: 'https://lib.gwe.go.kr/' },
    { key: 'jeju',   region: '제주', name: '제주 공공도서관 · 도 전체', built: true,
      site: 'https://www.jeju.go.kr/lib/service/search/simple.htm?q=' }
  ];

  /* 전국 공공도서관 목록 (libraries-kr.js) ------------------------------------
     '도서관 찾기'는 이 목록을 검색해 보여 주고, ★로 즐겨찾기에 담습니다.
     배열 한 줄: [도서관명, 시도, 시군구, 홈페이지, 실시간엔진, 휴관일] */
  var KR_ROWS = (window.KR_LIBS && window.KR_LIBS.length) ? window.KR_LIBS : [];
  var KR_LIBS = [];
  var LIB_BY_KEY = {};

  (function indexLibraries() {
    var i;
    for (i = 0; i < LIBS.length; i++) LIB_BY_KEY[LIBS[i].key] = LIBS[i];
    for (i = 0; i < KR_ROWS.length; i++) {
      var row = KR_ROWS[i] || [];
      var nm = String(row[0] == null ? '' : row[0]).trim();
      if (!nm) continue;
      var engine = String(row[4] == null ? '' : row[4]).trim();
      var it = {
        key: 'k' + i,
        name: nm,
        region: String(row[1] == null ? '' : row[1]).trim(),
        sigungu: String(row[2] == null ? '' : row[2]).trim(),
        site: String(row[3] == null ? '' : row[3]).trim(),
        engine: engine,
        closed: String(row[5] == null ? '' : row[5]).trim(),
        built: !!engine,
        nw: true
      };
      KR_LIBS.push(it);
      LIB_BY_KEY[it.key] = it;
    }
  })();

  /* 서버(nw_library_list)가 알려 주는 실시간 조회 가능 목록.
     새 SQL을 아직 넣지 않은 서버라면 함수가 없으므로, 아래 기본 목록만 씁니다. */
  var LIVE_FALLBACK = { seoul: 1, sen: 1, incheon: 1, goe: 1,
                        busan: 1, 'daegu-beomeo': 1, 'daegu-suseong': 1, jeju: 1, cne: 1, ulsan: 1,
                        jge: 1, gn: 1, jungnang: 1, paju: 1, gbelib: 1,
                        snlib: 1, yongin: 1, goyang: 1, osan: 1, pocheon: 1,
                        mapo: 1, yslib: 1,
                        gunpo: 1, pyxis: 1, yangju: 1, namyangju: 1, wonju: 1 };
                        /* gunpo:6 · pyxis:lib.guro.go.kr:35 처럼 지점별 키도 앞부분으로 판단 */
  var serverLive = null;        // null = 모름(기본 목록 사용) / 객체 = 서버가 알려 준 목록
  var serverLiveAsked = false;
  var liveDenied = {};          // 서버가 모른다고 답한 엔진(다시 물어보지 않음)

  function liveOk(engine) {
    if (!engine) return false;
    if (liveDenied[engine]) return false;
    if (serverLive) return !!serverLive[engine];
    if (LIVE_FALLBACK[engine]) return true;
    /* sen:111020 · incheon:md · goe:ma 처럼 지역 통합도서관의 한 곳이면 앞부분으로 판단 */
    var head = String(engine).split(':')[0];
    return !!LIVE_FALLBACK[head];
  }

  function askServerLibraries() {
    if (serverLiveAsked || !isRemote()) return;
    serverLiveAsked = true;
    Promise.resolve()
      .then(function () { return rpc('nw_library_list', {}); })
      .then(function (res) {
        var map = {}, n = 0;
        if (Array.isArray(res)) {
          res.forEach(function (l) {
            if (l && l.key && l.built) { map[l.key] = 1; n += 1; }
          });
        }
        if (n) serverLive = map;   // 서버가 알려 준 목록이 있을 때만 교체
        renderLibFavs();
        if ($('libPicker') && !$('libPicker').hidden) renderLibPicker();
      })
      .catch(function () { serverLive = null; });
  }

  var SHEET_IDS = {
    add: 'addSheet',
    book: 'bookSheet',
    capture: 'captureSheet',
    wish: 'wishSheet',
    lib: 'libSheet',
    picker: 'libPicker'
  };

  var OCR_CDN = 'https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js';
  var OCR_PATHS = {
    workerPath: 'https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/worker.min.js',
    corePath: 'https://cdn.jsdelivr.net/npm/tesseract.js-core@5.1.0',
    langPath: 'https://tessdata.projectnaptha.com/4.0.0'
  };

  var GOOGLE_URL = 'https://www.googleapis.com/books/v1/volumes';
  var OPENLIB_URL = 'https://openlibrary.org/search.json';

  var COVER_COLORS = [
    ['#7E5B3F', '#5A3E27'],
    ['#6E7F63', '#49573F'],
    ['#8A6A72', '#5F4550'],
    ['#4F6478', '#334553'],
    ['#A9793F', '#7A5426'],
    ['#6B5A7E', '#493C57'],
    ['#A85F4B', '#7A3E2E'],
    ['#4C6E6A', '#32514E']
  ];

  /* ============================================================
     2. 작은 도구들
     ============================================================ */
  function $(id) { return document.getElementById(id); }

  function pad2(n) { return (n < 10 ? '0' : '') + n; }

  function todayYmd() {
    try {
      return new Intl.DateTimeFormat('en-CA', {
        timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit'
      }).format(new Date());
    } catch (e) {
      var d = new Date();
      return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
    }
  }

  function hashOf(text) {
    var h = 0, s = String(text || '');
    for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 100003;
    return h;
  }

  function gradientFor(text) {
    var p = COVER_COLORS[hashOf(text) % COVER_COLORS.length];
    return 'linear-gradient(158deg, ' + p[0] + ' 0%, ' + p[1] + ' 100%)';
  }

  function uuid() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') return window.crypto.randomUUID();
    var b = new Uint8Array(16);
    if (window.crypto && window.crypto.getRandomValues) window.crypto.getRandomValues(b);
    else for (var i = 0; i < 16; i++) b[i] = Math.floor(Math.random() * 256);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    var h = [];
    for (var j = 0; j < 16; j++) h.push((b[j] + 0x100).toString(16).slice(1));
    return h.slice(0, 4).join('') + '-' + h.slice(4, 6).join('') + '-' + h.slice(6, 8).join('') +
      '-' + h.slice(8, 10).join('') + '-' + h.slice(10, 16).join('');
  }

  function readJSON(key, fallback) {
    try {
      var raw = localStorage.getItem(key);
      if (!raw) return fallback;
      var v = JSON.parse(raw);
      return v == null ? fallback : v;
    } catch (e) { return fallback; }
  }

  function writeJSON(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); return true; }
    catch (e) { return false; }
  }

  var toastTimer = null;
  function toast(msg) {
    var t = $('toast');
    t.classList.remove('with-act');
    t.textContent = msg;
    t.classList.add('show');
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.classList.remove('show'); }, 2600);
  }

  function hideToast() {
    var t = $('toast');
    if (t) t.classList.remove('show', 'with-act');
    if (toastTimer) { clearTimeout(toastTimer); toastTimer = null; }
  }

  /* 되돌리기 같은 버튼이 붙은 토스트 — 몇 초 동안만 보입니다 */
  function toastAction(msg, actionLabel, onAction, ms) {
    var t = $('toast');
    t.innerHTML = '';
    var span = document.createElement('span');
    span.className = 'toast-msg';
    span.textContent = msg;
    t.appendChild(span);
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'toast-act';
    btn.textContent = actionLabel;
    btn.addEventListener('click', function () {
      hideToast();
      try { onAction(); } catch (e) {}
    });
    t.appendChild(btn);
    t.classList.add('show', 'with-act');
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      t.classList.remove('show', 'with-act');
      toastTimer = null;
    }, ms || 6000);
  }

  /* ============================================================
     3. 상태
     ============================================================ */
  var state = {
    books: [],
    sort: localStorage.getItem(KEYS.sort) || 'recent',
    query: '',
    mode: null,       // 'new' | 'edit'
    editId: null,
    editCreatedAt: '',
    tmpCover: '',
    rating: null,
    deleteArmed: false,
    // 위시리스트 (첫 화면은 항상 위시리스트)
    tab: localStorage.getItem(KEYS.tab) === 'shelf' ? 'shelf' : 'wish',
    wish: [],
    wishSort: localStorage.getItem(KEYS.wishSort) || 'recent',
    wishSel: {},
    wishOpenId: null,
    wishDeleteArmed: false,
    favs: [],             // 즐겨찾기 도서관 key 들
    pickRegion: '전체',   // 도서관 찾기 시트의 지역 필터
    pickQuery: '',
    lib: null,            // 도서관 조회 상태
    libSeq: 0,
    cap: null             // 캡처/OCR 상태
  };

  function isRemote() { return !!(CONFIG.SUPABASE_URL && CONFIG.SUPABASE_ANON_KEY); }

  function apiBase() { return String(CONFIG.SUPABASE_URL).replace(/\/+$/, ''); }

  function libInfo(key) {
    return LIB_BY_KEY[key] || null;
  }

  /* 도서관 찾기 시트에 보여 줄 '지역 통합' 항목은 이미 따로 있습니다.
     (범어·수성은 전국 목록에 개별 도서관으로 들어 있어 통합 항목을 쓰지 않습니다) */
  var AGG_HIDDEN = { 'daegu-beomeo': 1, 'daegu-suseong': 1 };

  function libRegions() {
    var order = ['서울', '부산', '인천', '대구', '대전', '광주', '울산', '세종',
      '경기', '경남', '경북', '충남', '전남', '전북', '충북', '강원', '제주'];
    var has = {};
    var i;
    for (i = 0; i < LIBS.length; i++) if (!AGG_HIDDEN[LIBS[i].key]) has[LIBS[i].region] = 1;
    for (i = 0; i < KR_LIBS.length; i++) has[KR_LIBS[i].region] = 1;
    var out = ['전체'];
    for (i = 0; i < order.length; i++) if (has[order[i]]) out.push(order[i]);
    return out;
  }

  function readFavs() {
    var v = readJSON(KEYS.libsFav, []);
    if (!Array.isArray(v)) return [];
    return v.filter(function (k) { return !!libInfo(k); });
  }

  function writeFavs(list) {
    state.favs = list.slice(0, 8);
    writeJSON(KEYS.libsFav, state.favs);
  }

  function toggleFav(key) {
    if (!libInfo(key)) return;
    var i = state.favs.indexOf(key);
    if (i >= 0) state.favs.splice(i, 1);
    else state.favs.push(key);
    writeFavs(state.favs);
    renderLibFavs();
    renderLibPicker();
    toast(i >= 0 ? '즐겨찾기에서 뺐어요' : '즐겨찾기에 담았어요');
  }

  /* ============================================================
     4. 서버 통신
     ============================================================ */
  function ApiError(status, body) {
    this.name = 'ApiError';
    this.status = status;
    this.body = body || '';
    this.message = 'HTTP ' + status + ' ' + this.body;
  }
  ApiError.prototype = Object.create(Error.prototype);

  function rpc(fn, body) {
    if (!isRemote()) return Promise.reject(new Error('no-server'));
    var ctrl = ('AbortController' in window) ? new AbortController() : null;
    var timer = ctrl ? setTimeout(function () { ctrl.abort(); }, 15000) : null;
    return fetch(apiBase() + '/rest/v1/rpc/' + fn, {
      method: 'POST',
      headers: {
        'apikey': CONFIG.SUPABASE_ANON_KEY,
        'Authorization': 'Bearer ' + CONFIG.SUPABASE_ANON_KEY,
        'Content-Type': 'application/json',
        'Accept': 'application/json'
      },
      body: JSON.stringify(body || {}),
      signal: ctrl ? ctrl.signal : undefined
    }).then(function (res) {
      return res.text().then(function (text) {
        if (timer) clearTimeout(timer);
        if (!res.ok) throw new ApiError(res.status, text);
        if (!text) return null;
        try { return JSON.parse(text); } catch (e) { return text; }
      });
    });
  }

  function isAuthError(err) {
    if (!err || err.name !== 'ApiError') return false;
    if (err.status === 401 || err.status === 403) return true;
    var body = String(err.body);
    return body.indexOf('invalid_passcode') >= 0 ||
      body.indexOf('28000') >= 0 ||
      body.indexOf('가족 비밀번호가 달라요') >= 0;
  }

  function fetchJSON(url) {
    var ctrl = ('AbortController' in window) ? new AbortController() : null;
    var timer = ctrl ? setTimeout(function () { ctrl.abort(); }, 12000) : null;
    return fetch(url, { signal: ctrl ? ctrl.signal : undefined })
      .then(function (res) {
        if (timer) clearTimeout(timer);
        if (!res.ok) throw new Error('HTTP ' + res.status);
        return res.json();
      });
  }

  /* ============================================================
     5. 책 데이터
     ============================================================ */
  function rowToBook(r) {
    return {
      id: String(r.id),
      title: String(r.title || ''),
      author: String(r.author || ''),
      cover: String(r.cover || ''),
      date: String(r.read_date || '').slice(0, 10),
      rating: (r.rating === null || r.rating === undefined) ? null : Number(r.rating),
      review: String(r.review || ''),
      created_at: String(r.created_at || '')
    };
  }

  function isValidBook(b) {
    return b && typeof b === 'object' && typeof b.id === 'string' && typeof b.title === 'string';
  }

  function readCache() {
    var list = readJSON(KEYS.books, []);
    return Array.isArray(list) ? list.filter(isValidBook) : [];
  }

  function cacheBooks() {
    var slim = state.books.map(function (b) {
      var c = {
        id: b.id, title: b.title, author: b.author, date: b.date,
        rating: b.rating, review: b.review, created_at: b.created_at,
        cover: (b.cover && b.cover.indexOf('data:') === 0) ? '' : b.cover
      };
      return c;
    });
    if (!writeJSON(KEYS.books, slim)) writeJSON(KEYS.books, slim.map(function (b) {
      b.cover = ''; return b;
    }));
  }

  function sortVisible() {
    var q = state.query.trim().toLowerCase();
    var list = state.books.filter(function (b) {
      if (!q) return true;
      return (b.title + ' ' + b.author).toLowerCase().indexOf(q) >= 0;
    });
    list.sort(function (a, b) {
      if (state.sort === 'rating') {
        var ra = (a.rating === null || a.rating === undefined) ? -1 : a.rating;
        var rb = (b.rating === null || b.rating === undefined) ? -1 : b.rating;
        if (rb !== ra) return rb - ra;
      }
      var da = a.date || '', db = b.date || '';
      if (da !== db) return da < db ? 1 : -1;
      var ca = a.created_at || '', cb = b.created_at || '';
      if (ca !== cb) return ca < cb ? 1 : -1;
      return 0;
    });
    return list;
  }

  /* ============================================================
     6. 표지 그리기
     ============================================================ */
  function showPlaceholder(box, book) {
    box.style.background = gradientFor(book.title || '');
    var ph = document.createElement('div');
    ph.className = 'ph';
    var t = document.createElement('div');
    t.className = 'ph-title';
    t.textContent = book.title || '제목 없음';
    ph.appendChild(t);
    if (book.author) {
      var a = document.createElement('div');
      a.className = 'ph-author';
      a.textContent = book.author;
      ph.appendChild(a);
    }
    box.appendChild(ph);
  }

  function paintCover(box, book) {
    var img = box.querySelector('img');
    if (!img) {
      img = document.createElement('img');
      img.alt = '';
      box.appendChild(img);
    }
    var old = box.querySelector('.ph');
    if (old) old.remove();
    box.style.background = '';
    img.onerror = null;

    if (book.cover) {
      img.hidden = false;
      img.referrerPolicy = 'no-referrer';
      img.onerror = function () {
        var src = img.getAttribute('src') || '';
        // 알라딘 큰 표지가 없으면 작은 표지로 한 번만 다시
        if (src.indexOf('/cover500/') >= 0) {
          img.src = src.replace('/cover500/', '/cover200/');
          return;
        }
        img.hidden = true;
        img.removeAttribute('src');
        showPlaceholder(box, book);
      };
      img.src = book.cover;
    } else {
      img.hidden = true;
      img.removeAttribute('src');
      showPlaceholder(box, book);
    }
  }

  function makeDefaultCover(title, author) {
    var W = 480, H = 720;
    var c = document.createElement('canvas');
    c.width = W; c.height = H;
    var g = c.getContext('2d');
    var p = COVER_COLORS[hashOf(title) % COVER_COLORS.length];

    var grad = g.createLinearGradient(0, 0, W * 0.6, H);
    grad.addColorStop(0, p[0]);
    grad.addColorStop(1, p[1]);
    g.fillStyle = grad;
    g.fillRect(0, 0, W, H);

    g.globalAlpha = 0.055;
    g.fillStyle = '#ffffff';
    for (var i = 0; i < 46; i++) g.fillRect(0, Math.random() * H, W, 1);
    g.globalAlpha = 1;

    g.strokeStyle = 'rgba(255, 248, 236, .34)';
    g.lineWidth = 2;
    g.strokeRect(24, 24, W - 48, H - 48);

    var size = title.length > 26 ? 32 : title.length > 16 ? 38 : title.length > 8 ? 46 : 54;
    g.font = '700 ' + size + 'px "Apple SD Gothic Neo","Noto Sans KR","Malgun Gothic",serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillStyle = '#FDF6E9';

    var lines = wrapLines(g, title, W - 108).slice(0, 5);
    var lh = size * 1.34;
    var startY = H * 0.48 - (lines.length - 1) * lh / 2;
    for (var k = 0; k < lines.length; k++) g.fillText(lines[k], W / 2, startY + k * lh);

    g.fillStyle = 'rgba(253, 246, 233, .72)';
    g.fillRect(W / 2 - 26, H * 0.48 + (lines.length - 1) * lh / 2 + size * 1.05, 52, 2);

    if (author) {
      g.font = '400 22px "Apple SD Gothic Neo","Noto Sans KR","Malgun Gothic",serif';
      g.fillStyle = 'rgba(253, 246, 233, .85)';
      var au = String(author);
      while (g.measureText(au).width > W - 120 && au.length > 4) au = au.slice(0, au.length - 2);
      if (au !== String(author)) au = au.slice(0, -1) + '…';
      g.fillText(au, W / 2, H - 64);
    }

    try { return c.toDataURL('image/jpeg', 0.86); }
    catch (e) { return ''; }
  }

  function wrapLines(g, text, maxW) {
    var words = String(text).split(/\s+/).filter(Boolean);
    var lines = [], line = '';
    for (var i = 0; i < words.length; i++) {
      var t = line ? line + ' ' + words[i] : words[i];
      if (g.measureText(t).width > maxW && line) { lines.push(line); line = words[i]; }
      else line = t;
    }
    if (line) lines.push(line);

    var out = [];
    for (var j = 0; j < lines.length; j++) {
      var l = lines[j];
      if (g.measureText(l).width <= maxW) { out.push(l); continue; }
      var chunk = '';
      for (var c = 0; c < l.length; c++) {
        if (g.measureText(chunk + l[c]).width > maxW && chunk) { out.push(chunk); chunk = l[c]; }
        else chunk += l[c];
      }
      if (chunk) out.push(chunk);
    }
    return out;
  }

  function fileToCover(file) {
    return new Promise(function (resolve, reject) {
      var reader = new FileReader();
      reader.onload = function () {
        var img = new Image();
        img.onload = function () {
          var maxW = 520;
          var scale = Math.min(1, maxW / img.width);
          var w = Math.max(1, Math.round(img.width * scale));
          var h = Math.max(1, Math.round(img.height * scale));
          var c = document.createElement('canvas');
          c.width = w; c.height = h;
          var g = c.getContext('2d');
          g.fillStyle = '#FFFFFF';
          g.fillRect(0, 0, w, h);
          g.drawImage(img, 0, 0, w, h);
          try { resolve(c.toDataURL('image/jpeg', 0.82)); }
          catch (e) { reject(e); }
        };
        img.onerror = reject;
        img.src = reader.result;
      };
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
  }

  /* ============================================================
     7. 책장 그리기
     ============================================================ */
  /* 한 줄에 4권 고정 — 폰 390px 폭에서도 4권이 겹치지 않게 크기를 맞춤 */
  function perRow(width) {
    return 4;
  }

  function render() {
    var shelves = $('shelves');
    /* 다시 그려도 보던 위치가 그대로이도록 스크롤을 기억합니다 */
    var top = shelves ? shelves.scrollTop : 0;
    var y = window.scrollY || window.pageYOffset || 0;
    if (shelves) shelves.innerHTML = '';
    syncTabTheme();
    updateChrome();
    if (state.tab === 'wish') renderWishInto(shelves);
    else renderShelfInto(shelves);
    if (shelves && top) shelves.scrollTop = top;
    if (y) { try { window.scrollTo(0, y); } catch (e) {} }
  }

  /* 독서완료와 위시리스트를 배경색으로도 구분합니다 (크림 ↔ 연보라) */
  function syncTabTheme() {
    var wish = state.tab === 'wish';
    if (document.body) document.body.dataset.tab = wish ? 'wish' : 'shelf';
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', wish ? '#F2EDFA' : '#FBF6EE');
  }

  function updateChrome() {
    var isWish = state.tab === 'wish';

    var tabs = $('tabs').querySelectorAll('.tab');
    for (var i = 0; i < tabs.length; i++) {
      var on = tabs[i].getAttribute('data-tab') === state.tab;
      tabs[i].classList.toggle('is-on', on);
      tabs[i].setAttribute('aria-selected', on ? 'true' : 'false');
    }

    $('tabCountShelf').textContent = state.books.length ? String(state.books.length) : '0';
    $('tabCountWish').textContent = state.wish.length ? String(state.wish.length) : '0';

    $('sorts').hidden = isWish;
    $('sortsWish').hidden = !isWish;
    $('libPanel').hidden = !isWish;
    $('addBtn').textContent = '+ 담기';
    $('searchInput').placeholder = isWish ? '위시리스트에서 찾아보기' : '제목이나 저자로 찾아보기';

    $('countText').textContent = isWish
      ? (state.wish.length ? '담은 책 ' + state.wish.length + '권' : '')
      : (state.books.length ? '책 ' + state.books.length + '권' : '');

    /* 전체 선택 / 선택 해제 버튼 — 위시리스트에 책이 있을 때만 보입니다 */
    var selAllBtn = $('wishSelAll');
    if (selAllBtn) {
      selAllBtn.hidden = !isWish || !state.wish.length;
      var allOn = isWish && allWishSelected();
      selAllBtn.textContent = allOn ? '선택 해제' : '전체 선택';
      selAllBtn.classList.toggle('is-on', allOn);
      selAllBtn.setAttribute('aria-pressed', allOn ? 'true' : 'false');
    }

    if (isWish) {
      var sel = Object.keys(state.wishSel).filter(function (k) { return state.wishSel[k]; });
      if (sel.length) {
        $('libHint').innerHTML = '선택한 <b>' + sel.length + '권</b>을 도서관에서 찾아볼까요?';
      } else {
        var favInfo = state.favs.length ? libInfo(state.favs[0]) : null;
        var favName = favInfo ? favInfo.name : '';
        $('libHint').innerHTML = state.favs.length
          ? '담아 둔 책 <b>' + state.wish.length + '권</b>을 <b>' + favName + (state.favs.length > 1 ? ' 외 ' + (state.favs.length - 1) + '곳' : '') + '</b>에서 빌릴 수 있는지 청구기호와 함께 찾아봐요.'
          : '아래에서 <b>도서관을 즐겨찾기</b>로 담으면 담아 둔 책을 바로 대출 조회할 수 있어요.';
      }
    }

    /* 선택한 책을 한 번에 지우는 버튼 */
    var selDel = $('wishSelDel');
    if (selDel) {
      var selN = Object.keys(state.wishSel).filter(function (k) { return state.wishSel[k]; }).length;
      selDel.hidden = !isWish || !selN;
      selDel.textContent = selN ? selN + '권 삭제' : '선택 삭제';
      selDel.setAttribute('aria-label', selN ? '선택한 ' + selN + '권 위시리스트에서 지우기' : '선택 삭제');
    }
    renderLibFavs();
  }

  function renderShelfInto(shelves) {
    var list = sortVisible();

    if (!state.books.length) {
      shelves.appendChild(emptyBox('🌱', '아직 독서완료 책이 없어요', '위시리스트에서 읽은 책을 <strong>독서완료</strong>로 옮기면 여기에 꽂힙니다.<br />오른쪽 위 <strong>+ 담기</strong>로 바로 추가할 수도 있어요.'));
      return;
    }
    if (!list.length) {
      shelves.appendChild(emptyBox('🔍', '찾는 책이 없어요', '다른 제목이나 저자로 찾아보세요.'));
      return;
    }

    var n = perRow(shelves.clientWidth);
    for (var i = 0; i < list.length; i += n) {
      var row = document.createElement('div');
      row.className = 'shelf-row';

      var booksEl = document.createElement('div');
      booksEl.className = 'shelf-books';
      booksEl.style.gridTemplateColumns = 'repeat(' + n + ', minmax(0, 1fr))';

      var slice = list.slice(i, i + n);
      for (var j = 0; j < slice.length; j++) booksEl.appendChild(bookCard(slice[j]));

      var plank = document.createElement('div');
      plank.className = 'plank';

      row.appendChild(booksEl);
      row.appendChild(plank);
      shelves.appendChild(row);
    }
  }

  function emptyBox(emoji, title, html) {
    var box = document.createElement('div');
    box.className = 'empty';
    var e = document.createElement('span');
    e.className = 'empty-emoji';
    e.textContent = emoji;
    var s = document.createElement('strong');
    s.textContent = title;
    var p = document.createElement('p');
    p.innerHTML = html;
    box.appendChild(e); box.appendChild(s); box.appendChild(p);
    return box;
  }

  function bookCard(book) {
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'book';
    btn.setAttribute('aria-label', (book.title || '제목 없음') + (book.author ? ' · ' + book.author : '') + ' 기록 열기');

    var cover = document.createElement('span');
    cover.className = 'book-cover';

    paintCover(cover, book);

    if (book.rating !== null && book.rating !== undefined && book.rating > 0) {
      var badge = document.createElement('span');
      badge.className = 'book-badge';
      badge.textContent = '★ ' + (book.rating % 1 === 0 ? String(book.rating) : book.rating.toFixed(1));
      cover.appendChild(badge);
    }

    btn.appendChild(cover);
    btn.addEventListener('click', function () { openBook('edit', book); });
    return btn;
  }

  /* ============================================================
     7-2. 위시리스트 (읽고 싶은 책)
     ============================================================ */
  function isValidWish(w) {
    return w && typeof w === 'object' && typeof w.id === 'string' && typeof w.title === 'string';
  }

  function wishRowToItem(r) {
    return {
      id: String(r.id),
      title: String(r.title || ''),
      author: String(r.author || ''),
      cover: String(r.cover || ''),
      memo: String(r.memo || ''),
      source: String(r.source || ''),
      created_at: String(r.created_at || '')
    };
  }

  function readWishCache() {
    var list = readJSON(KEYS.wish, []);
    return Array.isArray(list) ? list.filter(isValidWish) : [];
  }

  function cacheWish() {
    var slim = state.wish.map(function (w) {
      return {
        id: w.id, title: w.title, author: w.author, memo: w.memo,
        source: w.source, created_at: w.created_at,
        cover: (w.cover && w.cover.indexOf('data:') === 0) ? '' : (w.cover || '')
      };
    });
    if (!writeJSON(KEYS.wish, slim)) {
      slim.forEach(function (w) { w.cover = ''; });
      writeJSON(KEYS.wish, slim);
    }
  }

  function sortWishVisible() {
    var q = state.query.trim().toLowerCase();
    var list = state.wish.filter(function (w) {
      if (!q) return true;
      return (w.title + ' ' + w.author).toLowerCase().indexOf(q) >= 0;
    });
    if (state.wishSort === 'manual') return list;   // 내가 끌어서 정한 순서 그대로
    list.sort(function (a, b) {
      if (state.wishSort === 'title') {
        return a.title.localeCompare(b.title, 'ko');
      }
      var ca = a.created_at || '', cb = b.created_at || '';
      if (ca !== cb) return ca < cb ? 1 : -1;
      return 0;
    });
    return list;
  }

  function renderWishInto(shelves) {
    var list = sortWishVisible();

    if (!state.wish.length) {
      shelves.appendChild(emptyBox('🕊', '위시리스트가 비어 있어요',
        '오른쪽 위 <strong>+ 담기</strong>로 읽고 싶은 책을 담아 보세요.<br />표지를 캡처해 올리면 제목을 읽어 드려요.'));      return;
    }
    if (!list.length) {
      shelves.appendChild(emptyBox('🔍', '찾는 책이 없어요', '다른 제목이나 저자로 찾아보세요.'));
      return;
    }

    var n = perRow(shelves.clientWidth);
    for (var i = 0; i < list.length; i += n) {
      var row = document.createElement('div');
      row.className = 'shelf-row';

      var booksEl = document.createElement('div');
      booksEl.className = 'shelf-books';
      booksEl.style.gridTemplateColumns = 'repeat(' + n + ', minmax(0, 1fr))';

      var slice = list.slice(i, i + n);
      for (var j = 0; j < slice.length; j++) booksEl.appendChild(wishCard(slice[j]));

      var plank = document.createElement('div');
      plank.className = 'plank';

      row.appendChild(booksEl);
      row.appendChild(plank);
      shelves.appendChild(row);
    }
  }

  function wishCard(item) {
    var box = document.createElement('div');
    var picked = !!state.wishSel[item.id];
    box.className = 'wish-item' + (picked ? ' is-picked' : '');
    box.setAttribute('data-id', item.id);

    var coverBtn = document.createElement('button');
    coverBtn.type = 'button';
    coverBtn.className = 'book wish-cover-btn';
    coverBtn.setAttribute('aria-label', (item.title || '제목 없음') + ' 위시리스트 책 열기');

    var cover = document.createElement('span');
    cover.className = 'book-cover';
    paintCover(cover, item);
    coverBtn.appendChild(cover);
    coverBtn.addEventListener('click', function () { openWishSheet(item.id); });

    var sel = document.createElement('button');
    sel.type = 'button';
    sel.className = 'wish-sel' + (picked ? ' on' : '');
    sel.textContent = '✓';
    sel.title = '도서관 조회에 넣기';
    sel.setAttribute('aria-label', (item.title || '') + ' 도서관 조회에 넣기');
    sel.setAttribute('aria-pressed', picked ? 'true' : 'false');
    sel.addEventListener('click', function (e) {
      e.preventDefault();
      e.stopPropagation();
      toggleWishSel(item.id);
    });

    box.appendChild(coverBtn);
    box.appendChild(sel);

    /* 끌어서 순서 바꾸기 (마우스·터치 모두) */
    box.addEventListener('pointerdown', wishPointerDown);
    return box;
  }

  function findWish(id) {
    for (var i = 0; i < state.wish.length; i++) {
      if (state.wish[i].id === id) return state.wish[i];
    }
    return null;
  }

  function toggleWishSel(id) {
    if (state.wishSel[id]) delete state.wishSel[id];
    else state.wishSel[id] = true;
    syncWishSelUI(id);
  }

  /* 책장을 다시 그리지 않고 그 책 카드와 위쪽 안내만 새로 고칩니다
     (아래쪽 책을 연달아 골라도 화면이 맨 위로 튀지 않습니다) */
  function syncWishSelUI(id) {
    var on = !!state.wishSel[id];
    var cards = document.querySelectorAll('.wish-item');
    for (var i = 0; i < cards.length; i++) {
      if (cards[i].getAttribute('data-id') !== id) continue;
      cards[i].classList.toggle('is-picked', on);
      var b = cards[i].querySelector('.wish-sel');
      if (b) {
        b.classList.toggle('on', on);
        b.setAttribute('aria-pressed', on ? 'true' : 'false');
      }
      break;
    }
    updateChrome();
  }

  function syncWishChips() {
    var box = $('sortsWish');
    if (!box) return;
    var chips = box.querySelectorAll('.chip');
    for (var i = 0; i < chips.length; i++) {
      chips[i].classList.toggle('is-on', chips[i].getAttribute('data-wsort') === state.wishSort);
    }
  }

  /* ---- 선택한 책 한 번에 지우기 (되돌리기 가능) ---- */
  function deleteSelectedWish() {
    var ids = Object.keys(state.wishSel).filter(function (k) { return state.wishSel[k]; });
    if (!ids.length) return;
    if (!window.confirm(ids.length + '권을 위시리스트에서 지울까요?\n지운 뒤에도 되돌릴 수 있어요.')) return;

    var removed = [];
    state.wish.forEach(function (w, i) {
      if (ids.indexOf(w.id) >= 0) removed.push({ item: w, at: i });
    });
    state.wish = state.wish.filter(function (w) { return ids.indexOf(w.id) < 0; });
    state.wishSel = {};
    cacheWish();
    render();

    toastAction(removed.length + '권을 지웠어요', '되돌리기', function () {
      removed.slice().sort(function (a, b) { return a.at - b.at; }).forEach(function (r) {
        var at = Math.min(r.at, state.wish.length);
        state.wish.splice(at, 0, r.item);
      });
      cacheWish();
      render();
      toast('되돌렸어요');
    }, 8000);
  }

  /* ---- 위시리스트 드래그로 순서 바꾸기 ---- */
  var WISH_DRAG = { node: null, id: '', active: false, moved: false, mouse: false, timer: null, scrollTimer: null, lastY: 0 };

  function blockTouchScroll(e) { if (e.cancelable) e.preventDefault(); }

  function startWishAutoScroll() {
    if (WISH_DRAG.scrollTimer) return;
    WISH_DRAG.scrollTimer = setInterval(function () {
      if (!WISH_DRAG.active) return;
      var shelves = $('shelves');
      if (!shelves || !WISH_DRAG.lastY) return;
      var r = shelves.getBoundingClientRect();
      if (WISH_DRAG.lastY < r.top + 72) shelves.scrollTop -= 12;
      else if (WISH_DRAG.lastY > r.bottom - 72) shelves.scrollTop += 12;
    }, 40);
  }

  function beginWishDrag() {
    if (!WISH_DRAG.node || WISH_DRAG.active) return;
    WISH_DRAG.active = true;
    WISH_DRAG.node.classList.add('is-dragging');
    document.body.classList.add('wish-dragging');
    document.addEventListener('touchmove', blockTouchScroll, { passive: false });
    startWishAutoScroll();
    try { if (navigator.vibrate) navigator.vibrate(8); } catch (e) {}
  }

  function wishDragCleanup() {
    var d = WISH_DRAG;
    if (d.timer) { clearTimeout(d.timer); d.timer = null; }
    if (d.scrollTimer) { clearInterval(d.scrollTimer); d.scrollTimer = null; }
    document.removeEventListener('pointermove', onWishDragMove, true);
    document.removeEventListener('pointerup', onWishDragEnd, true);
    document.removeEventListener('pointercancel', onWishDragEnd, true);
    document.removeEventListener('touchmove', blockTouchScroll, { passive: false });
    document.body.classList.remove('wish-dragging');
    if (d.node) d.node.classList.remove('is-dragging');
    d.node = null; d.id = ''; d.active = false; d.moved = false; d.mouse = false; d.lastY = 0;
  }

  function wishPointerDown(e) {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    var t = e.target;
    if (t && t.closest && t.closest('.wish-sel')) return;

    wishDragCleanup();
    var d = WISH_DRAG;
    d.node = e.currentTarget;
    d.id = d.node.getAttribute('data-id') || '';
    d.mouse = (e.pointerType === 'mouse');
    d.lastY = e.clientY;
    d._x = e.clientX;
    d._y = e.clientY;
    if (!d.mouse) {
      d.timer = setTimeout(function () { d.timer = null; beginWishDrag(); }, 260);
    }
    document.addEventListener('pointermove', onWishDragMove, true);
    document.addEventListener('pointerup', onWishDragEnd, true);
    document.addEventListener('pointercancel', onWishDragEnd, true);
  }

  function onWishDragMove(e) {
    var d = WISH_DRAG;
    if (!d.node) return;
    d.lastY = e.clientY;
    var dx = e.clientX - d._x, dy = e.clientY - d._y;
    if (!d.active) {
      if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
      if (d.timer) { clearTimeout(d.timer); d.timer = null; }
      if (d.mouse) beginWishDrag();
      else { wishDragCleanup(); return; }   // 터치는 길게 눌러야 드래그
    }
    d.moved = true;
    if (e.cancelable) e.preventDefault();

    var under = document.elementFromPoint(e.clientX, e.clientY);
    var target = (under && under.closest) ? under.closest('.wish-item') : null;
    if (!target || target === d.node) return;
    var r = target.getBoundingClientRect();
    var after = e.clientY > r.top + r.height / 2;
    var parent = target.parentNode;
    if (!parent) return;
    if (after) parent.insertBefore(d.node, target.nextSibling);
    else parent.insertBefore(d.node, target);
  }

  function onWishDragEnd() {
    var d = WISH_DRAG;
    var wasDrag = !!(d.active && d.moved);
    wishDragCleanup();
    if (!wasDrag) return;

    /* 드래그가 끝난 뒤 따라오는 클릭(상세 열기)을 한 번만 막습니다 */
    var killer = function (ev) { ev.preventDefault(); ev.stopPropagation(); };
    document.addEventListener('click', killer, true);
    setTimeout(function () { document.removeEventListener('click', killer, true); }, 360);

    commitWishOrder();
  }

  function commitWishOrder() {
    var shelves = $('shelves');
    if (!shelves) return;
    var nodes = shelves.querySelectorAll('.wish-item');
    var domIds = [];
    for (var i = 0; i < nodes.length; i++) domIds.push(nodes[i].getAttribute('data-id'));
    if (!domIds.length) return;

    var byId = {};
    state.wish.forEach(function (w) { byId[w.id] = w; });

    var slot = 0;
    state.wish = state.wish.map(function (w) {
      if (domIds.indexOf(w.id) < 0) return w;
      var id = domIds[slot];
      slot += 1;
      return byId[id] || w;
    });

    if (state.wishSort !== 'manual') {
      state.wishSort = 'manual';
      try { localStorage.setItem(KEYS.wishSort, 'manual'); } catch (e) {}
    }
    cacheWish();   // localStorage(lb.v1.wish) 순서까지 바로 저장
    render();
    syncWishChips();
    toast('순서를 저장했어요');
  }

  /* 지금 보이는 위시리스트 책이 모두 선택돼 있는지 */
  function allWishSelected() {
    var list = sortWishVisible();
    if (!list.length) return false;
    for (var i = 0; i < list.length; i++) {
      if (!state.wishSel[list[i].id]) return false;
    }
    return true;
  }

  /* 전체 선택 ↔ 선택 해제 (검색 중이면 지금 보이는 책만) */
  function toggleWishSelAll() {
    var list = sortWishVisible();
    if (!list.length) return;
    var on = allWishSelected();
    for (var i = 0; i < list.length; i++) {
      if (on) delete state.wishSel[list[i].id];
      else state.wishSel[list[i].id] = true;
    }
    render();
    toast(on ? '선택을 모두 풀었어요' : list.length + '권을 모두 선택했어요');
  }

  function addWishItem(data, quiet) {
    var title = String(data.title || '').trim();
    if (!title) return null;
    var item = {
      id: uuid(),
      title: title.slice(0, 200),
      author: String(data.author || '').trim().slice(0, 200),
      cover: String(data.cover || '').trim(),
      memo: String(data.memo || '').trim().slice(0, 500),
      summary: String(data.summary || '').trim().slice(0, 1000),
      source: String(data.source || '').trim().slice(0, 40),
      created_at: new Date().toISOString()
    };
    state.wish.unshift(item);
    cacheWish();
    if (!item.cover) enrichWishCover(item.id, item.title, item.author);
    if (!quiet) render();
    return item;
  }

  /* 표지가 없이 담은 책은 알라딘에서 표지를 찾아 채워 봅니다 (이 기기에만 저장) */
  function enrichWishCover(id, title, author) {
    if (!isRemote()) return;
    searchServer(title).then(function (list) {
      var top = rankResults(list || [], title)[0];
      if (!top || !top.cover) return;
      var it = findWish(id);
      if (!it || it.cover) return;
      it.cover = top.cover;
      if (!it.author && top.author) it.author = top.author;
      cacheWish();
      render();
    }).catch(function () {});
  }

  function removeWish(id, quiet) {
    state.wish = state.wish.filter(function (w) { return w.id !== id; });
    delete state.wishSel[id];
    cacheWish();
    if (!quiet) render();
  }

  function markRead(id) {
    var item = findWish(id);
    if (!item) return;

    var book = {
      id: uuid(),
      title: item.title,
      author: item.author || '',
      cover: item.cover || '',
      date: todayYmd(),
      rating: null,
      review: '',
      summary: String(item.summary || ''),
      created_at: new Date().toISOString()
    };

    upsertLocal(book);
    removeWish(id, true);

    closeSheet('wish');
    switchTab('shelf');
    render();
    // 잘못 눌렀을 때를 위해 잠시 되돌리기 버튼을 보여 줍니다
    toastAction('독서완료로 옮겼어요', '되돌리기', function () {
      undoMarkRead(book, item);
    }, 6000);
    openBook('edit', book);
  }

  /* '읽음' 되돌리기: 독서완료에서 빼고 위시리스트로 원래대로 돌려 놓습니다 */
  function undoMarkRead(book, item) {
    closeSheet('book');
    removeLocal(book.id);
    render();

    if (state.wish.some(function (w) { return normKey(w.title) === normKey(item.title); })) {
      // 이미 같은 책이 위시리스트에 있으면 중복해서 넣지 않습니다
    } else {
      state.wish.unshift(item);
      cacheWish();
    }

    switchTab('wish');
    render();
    toast('위시리스트로 되돌렸어요');
  }

  function openWishSheet(id) {
    var item = findWish(id);
    if (!item) return;
    state.wishOpenId = id;
    state.wishDeleteArmed = false;

    $('wDelete').classList.remove('armed');
    $('wDelete').textContent = '빼기';
    $('wTitle').textContent = item.title;
    $('wAuthor').textContent = item.author || '저자 정보 없음';
    $('wDate').textContent = item.created_at
      ? '담은 날 ' + String(item.created_at).slice(0, 10)
      : '';
    paintCover($('wCoverBox'), item);

    /* 줄거리 — 있으면 보여 주고, 없으면 칸을 숨깁니다 */
    var sum = String(item.summary || '').trim();
    if ($('wSummaryBox')) {
      $('wSummaryBox').hidden = !sum;
      if (sum) $('wSummaryText').textContent = sum;
    }
    openSheet('wish');
  }

  /* ---- 이 기기에만 저장 (다른 사람과 섞이지 않음) ---- */
  function isMissingFunction(err) {
    if (!err || err.name !== 'ApiError') return false;
    if (err.status === 404) return true;
    var b = String(err.body || '');
    return b.indexOf('PGRST202') >= 0 || b.indexOf('Could not find the function') >= 0;
  }

  /* 서버가 아직 모르는 도서관(엔진)을 부를 때 오는 오류 */
  function isUnknownLib(err) {
    if (!err) return false;
    var b = String(err.body || err.message || '');
    return b.indexOf('지원하지 않는') >= 0;
  }

  /* 첫 접속에 추천 도서 142권을 위시리스트에 깔아 줍니다 (기기별 1회) */
  function seedWishlistIfEmpty() {
    var seeded = false;
    try { seeded = localStorage.getItem(KEYS.seeded) === '1'; } catch (e) {}
    if (seeded) return;
    if (state.wish.length) { try { localStorage.setItem(KEYS.seeded, '1'); } catch (e) {} return; }
    var seed = window.LB_SEED || [];
    if (!Array.isArray(seed) || !seed.length) return;
    state.wish = seed.map(function (b) {
      return {
        id: String(b.id),
        title: String(b.title || ''),
        author: String(b.author || ''),
        cover: String(b.cover || ''),
        memo: String(b.memo || ''),
        summary: String(b.summary || ''),
        source: '추천도서',
        created_at: String(b.created_at || new Date().toISOString())
      };
    });
    cacheWish();
    try { localStorage.setItem(KEYS.seeded, '1'); } catch (e) {}
  }

  /* 이미 추천도서를 담아 둔 기기에도 줄거리·오타 수정·표지 교체를 반영합니다. */
  function backfillSeedSummaries() {
    var seed = window.LB_SEED || [];
    if (!Array.isArray(seed) || !seed.length) return;
    var byId = {}, byTitle = {}, changed = false;
    seed.forEach(function (b) {
      if (!b || !b.summary) return;
      byId[String(b.id)] = b;
      byTitle[normKey(b.title)] = b;
    });
    var hasFirstFuture = state.wish.some(function (w) {
      return normKey(w.title) === normKey('먼저 온 미래');
    });
    var nextWish = [];
    state.wish.forEach(function (w) {
      if (w.id === 'seed-041' || w.title === '필연적 롤차의 지대') {
        w.title = '필연적 혼자의 시대';
        w.cover = 'https://image.aladin.co.kr/product/38466/75/cover500/k842135919_1.jpg';
        if (!String(w.memo || '').trim() || String(w.memo).indexOf('표지 미확인') >= 0) {
          w.memo = '2026 올해의 추천 책 · 추천 2';
        }
        changed = true;
      }
      if ((w.id === 'seed-049' || (w.title === '그리스 로마신화' && w.author === '이디스 해밀턴'))
          && String(w.cover || '').indexOf('k822030604_1.jpg') >= 0) {
        w.cover = 'https://image.aladin.co.kr/product/29205/30/cover500/k592837286_1.jpg';
        changed = true;
      }
      if (w.id === 'seed-070' || (w.title === '미래' && w.author === '장강명')) {
        changed = true;
        if (hasFirstFuture) return;
        w.title = '먼저 온 미래';
        w.cover = 'https://image.aladin.co.kr/product/36659/88/cover500/8962626608_1.jpg';
        w.memo = '2025·2026 올해의 추천 책';
      }
      if (!String(w.summary || '').trim()) {
        var hit = byId[String(w.id)] || byTitle[normKey(w.title)];
        if (hit) { w.summary = String(hit.summary); changed = true; }
      }
      nextWish.push(w);
    });
    if (changed) {
      state.wish = nextWish;
      cacheWish();
    }
  }

  function loadWish() {
    state.wish = readWishCache();
    seedWishlistIfEmpty();
    backfillSeedSummaries();
    render();
    return Promise.resolve();
  }

  /* ============================================================
     7-3. 주변 도서관 대출 조회 (범어도서관 / 수성도서관)
     ============================================================ */
  function wishLookupItems() {
    var sel = Object.keys(state.wishSel).filter(function (k) { return state.wishSel[k]; });
    var source = sel.length
      ? state.wish.filter(function (w) { return sel.indexOf(w.id) >= 0; })
      : state.wish.slice();
    return source.map(function (w) {
      return { key: w.id, title: w.title, author: w.author || '', cover: coverForWish(w) };
    });
  }

  /* 도서관 조회 결과에 붙일 작은 표지 — 위시리스트에 저장된 표지를 쓰고,
     없으면 책장에 같은 책이 있을 때 그 표지를 빌려 옵니다. */
  function coverForWish(w) {
    var c = String((w && w.cover) || '').trim();
    if (c) return c;
    var key = normKey(w && w.title);
    if (!key) return '';
    for (var i = 0; i < state.books.length; i++) {
      var b = state.books[i];
      if (b.cover && normKey(b.title) === key) return String(b.cover).trim();
    }
    return '';
  }

  /* 결과 카드 왼쪽에 붙는 책 표지 썸네일 (표지가 없으면 제목이 든 미니 표지) */
  function libCoverNode(it) {
    var box = el('span', 'lib-cover');
    var book = { title: it.title || '', author: it.author || '', cover: it.cover || '' };
    if (!book.cover) book.cover = coverForWish(it);
    paintCover(box, book);
    return box;
  }

  /* 서버 함수(nw_lib_check_start)는 한 번에 15권까지 받습니다.
     도서관 서버가 한꺼번에 몰리면 버거워하므로 8권씩 묶고 사이에 400ms 쉬어 가며
     차례로 물어보고, 돌아온 요청 번호를 모았다가 결과를 한꺼번에 받아옵니다. */
  var LIB_CHUNK = 8;        // check_start 가 받는 최대 권수 (많이 보내면 도서관 서버가 버거워해요)
  var LIB_CHUNK_PAUSE = 400; // 묶음 사이 숨 고르기(ms)
  var LIB_POLL_BATCH = 15; // check_result 한 번에 물어볼 요청 수

  function startLibraryLookup(libKey, opts) {
    if (state.tab !== 'wish') switchTab('wish');
    var info = libInfo(libKey);
    if (!info) { toast('도서관을 먼저 골라 주세요'); return; }

    /* 실시간 엔진: 전국 목록의 도서관은 engine 값으로 서버에 물어봅니다 */
    var engine = String(info.engine || (info.nw ? '' : (info.built ? info.key : '')));
    var live = liveOk(engine);

    var selCount = Object.keys(state.wishSel).filter(function (k) { return state.wishSel[k]; }).length;
    var retryItems = (opts && opts.items && opts.items.length) ? opts.items.slice() : null;
    if (!retryItems && !selCount && state.wish.length > 30) {
      toast('조회할 책을 먼저 선택해 주세요. (위시리스트 ' + state.wish.length + '권 전체는 한 번에 조회하지 않아요)');
      switchTab('wish');
      return;
    }
    var items = retryItems || wishLookupItems();
    if (!items.length) {
      toast('먼저 위시리스트에 책을 담아 주세요');
      return;
    }

    /* 고른 도서관 이름을 기억해 두면, 통합 검색에서 그 도서관 소장본이 맨 위로 옵니다.
       (여러 곳을 한꺼번에 찾는 통합 항목은 이름이 '… · 18곳' 꼴이라 걸러 냅니다) */
    var pickName = pickFilterName(info);

    state.libSeq += 1;
    state.lib = {
      lib: libKey,
      rowKey: libKey,          // 결과가 오면 lib 은 엔진 이름으로 바뀝니다. 목록 속 도서관은 따로 기억합니다.
      closed: String(info.closed || ''),
      engine: engine,
      name: info.name,
      site: info.site || '',
      filter: pickName,
      built: live,
      note: info.note || '',
      items: items,          // 선택한 책 전부
      retryOnly: retryItems ? retryItems.length : 0,   // 실패한 책만 다시 찾을 때 그 권수
      copies: {},
      failed: {},
      pending: [],
      phase: 'start',
      chunkTotal: 0,
      chunkDone: 0,
      seq: state.libSeq
    };
    openSheet('lib');
    renderLibSheet();

    if (!live) {
      state.lib.phase = 'unsupported';
      renderLibSheet();
      return;
    }

    var seq = state.lib.seq;
    var chunks = [];
    for (var i = 0; i < items.length; i += LIB_CHUNK) chunks.push(items.slice(i, i + LIB_CHUNK));
    state.lib.chunkTotal = chunks.length;

    var at = 0;
    function sendChunk() {
      if (!state.lib || state.lib.seq !== seq) return;
      if (at >= chunks.length) {
        state.lib.phase = state.lib.pending.length ? 'poll' : 'done';
        renderLibSheet();
        if (state.lib.pending.length) pollLibrary(0);
        return;
      }
      var chunk = chunks[at];
      at += 1;

      rpc('nw_lib_check_start', {
        p_lib: engine,
        p_queries: chunk.map(function (it) { return { key: it.key, title: it.title, lib_name: state.lib.name }; })
      }).then(function (res) {
        if (!state.lib || state.lib.seq !== seq) return;
        ((res && res.cached) || []).forEach(applyLibResult);
        ((res && res.requests) || []).forEach(function (r) {
          if (r && r.id !== undefined && r.id !== null) state.lib.pending.push(r);
        });
        state.lib.chunkDone = at;
        renderLibSheet();
        nextChunk();
      }).catch(function (err) {
        if (!state.lib || state.lib.seq !== seq) return;
        if (isMissingFunction(err)) {
          state.lib.phase = 'setup';
          state.lib.error = (err && err.message) ? String(err.message).slice(0, 120) : '';
          renderLibSheet();
          return;
        }
        /* 새 SQL을 넣지 않은 서버는 이 도서관(엔진)을 아직 모릅니다.
           앱이 멈추지 않도록 도서관 사이트로 안내만 해 줍니다. */
        if (isUnknownLib(err)) {
          liveDenied[engine] = 1;
          state.lib.phase = 'unsupported';
          state.lib.softNote = '이 도서관의 실시간 조회는 서버 준비가 끝나면 열려요.';
          renderLibSheet();
          return;
        }
        // 한 묶음이 실패해도 나머지 묶음은 계속 물어봅니다
        var msg = (err && err.message) ? String(err.message).slice(0, 120) : 'error';
        chunk.forEach(function (it) {
          if (!state.lib.copies[it.key]) state.lib.failed[it.key] = msg;
        });
        state.lib.chunkDone = at;
        renderLibSheet();
        nextChunk();
      });
    }
    /* 묶음 사이에 400ms 숨 고르기 — 도서관 서버가 잠깐 쉴 틈을 줍니다 */
    function nextChunk() {
      if (!state.lib || state.lib.seq !== seq) return;
      if (at === 0) { sendChunk(); return; }
      setTimeout(sendChunk, LIB_CHUNK_PAUSE);
    }
    nextChunk();
  }

  function applyLibResult(r) {
    if (!state.lib || !r || !r.key) return;
    if (r.error) state.lib.failed[r.key] = r.error;
    state.lib.copies[r.key] = Array.isArray(r.copies) ? r.copies : [];
    if (r.lib) state.lib.lib = r.lib;
  }

  function pollLibrary(tries) {
    if (!state.lib || state.lib.phase !== 'poll') return;
    // 묶음이 여러 개면 기다릴 요청도 많아집니다(요청 하나당 최대 60초까지 기다림)
    var limit = Math.max(30, (state.lib.chunkTotal || 1) * 25);
    if (tries > limit) {
      state.lib.phase = 'done';
      state.lib.timedOut = true;
      renderLibSheet();
      return;
    }
    var seq = state.lib.seq;
    setTimeout(function () {
      if (!state.lib || state.lib.seq !== seq) return;
      if (!state.lib.pending.length) { state.lib.phase = 'done'; renderLibSheet(); return; }

      // 한 번에 너무 많이 물으면 응답이 늦어지므로 나눠서 확인합니다
      var batch = state.lib.pending.slice(0, LIB_POLL_BATCH);
      var rest = state.lib.pending.slice(LIB_POLL_BATCH);

      rpc('nw_lib_check_result', {
        p_ids: batch
      }).then(function (res) {
        if (!state.lib || state.lib.seq !== seq) return;
        ((res && res.results) || []).forEach(applyLibResult);
        state.lib.pending = ((res && res.pending) || []).concat(rest);
        if (!state.lib.pending.length) state.lib.phase = 'done';
        renderLibSheet();
        if (state.lib.pending.length) pollLibrary(tries + 1);
      }).catch(function (err) {
        if (!state.lib || state.lib.seq !== seq) return;
        state.lib.phase = 'error';
        state.lib.error = (err && err.message) ? String(err.message).slice(0, 120) : '';
        renderLibSheet();
      });
    }, 800);
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = String(text);
    return e;
  }

  function renderLibSheet() {
    var body = $('libBody');
    body.innerHTML = '';
    var st = state.lib;
    if (!st) return;

    $('libSheetTitle').textContent = st.name + ' 대출 조회';

    /* 시트 맨 위에 이 도서관의 휴관일 안내 (오늘이 휴관일이면 빨간 배지) */
    var closedText = String(st.closed || '');
    if (!closedText) {
      var libNow = libInfo(st.rowKey || st.lib);
      if (libNow) closedText = String(libNow.closed || '');
    }
    if (closedText) {
      var cban = el('div', 'lib-closed-banner');
      cban.appendChild(el('span', 'lcb-cal', '🗓'));
      cban.appendChild(el('span', 'lcb-text', closedNoteText(closedText)));
      if (isLibraryClosedToday(closedText)) cban.appendChild(closedBadgeNode());
      body.appendChild(cban);
    }

    if (st.phase === 'setup' || st.phase === 'error' || st.phase === 'unsupported') {
      if (st.error && window.console) console.warn('[library]', st.error);
      var msg = st.phase === 'setup'
        ? '실시간 도서관 조회를 준비 중이에요. 잠시 뒤 다시 시도하거나, 아래 도서관 사이트에서 직접 확인해 주세요.'
        : (st.phase === 'unsupported'
          ? ((st.softNote ? st.softNote + ' ' : '') + '아래 도서관 사이트에서 직접 확인해 주세요.')
          : '도서관에 물어보지 못했어요. 잠시 뒤 다시 시도해 주세요.');
      body.appendChild(el('p', 'cap-status warn', msg));
      if (st.note) body.appendChild(el('p', 'lib-note', st.note));

      if (st.phase !== 'unsupported') {
        var retry = document.createElement('button');
        retry.type = 'button';
        retry.className = 'mini-btn solid';
        retry.style.marginTop = '10px';
        retry.style.height = '38px';
        retry.style.padding = '0 16px';
        retry.style.borderRadius = '12px';
        retry.textContent = '다시 찾아보기';
        retry.addEventListener('click', function () {
          var lib = st.lib;
          startLibraryLookup(lib);
        });
        body.appendChild(retry);
      }
      var siteLink = libSiteLink(st);
      if (siteLink) body.appendChild(siteLink);
      return;
    }

    // 집계
    var totalAvail = 0, totalNone = 0, totalWait = 0;
    st.items.forEach(function (it) {
      var copies = st.copies[it.key];
      if (!copies || st.failed[it.key]) { totalWait += 1; return; }
      var av = copies.filter(isCopyAvail);
      if (av.length) totalAvail += 1; else totalNone += 1;
    });

    var sum = el('div', 'lib-summary');
    function stat(num, label, cls) {
      var d = el('div', 'lib-stat' + (cls ? ' ' + cls : ''));
      d.appendChild(el('b', '', num));
      d.appendChild(el('span', '', label));
      sum.appendChild(d);
    }
    stat(st.items.length, '찾아본 책');
    stat(totalAvail, '지금 대출가능', 'ok');
    stat(totalNone, '빌릴 수 없음', 'no');
    body.appendChild(sum);

    if (st.retryOnly) {
      body.appendChild(el('p', 'lib-note',
        '확인하지 못했던 ' + st.retryOnly + '권만 다시 찾았어요.'));
    }

    if (st.filter) {
      /* 고른 도서관 말고 다른 분관 소장본이 섞여 나올 때만 안내합니다 */
      var anyOther = false;
      for (var oi = 0; oi < st.items.length && !anyOther; oi++) {
        var cps = st.copies[st.items[oi].key] || [];
        for (var ci = 0; ci < cps.length; ci++) {
          if (!copyIsMine(cps[ci].location, st.filter)) { anyOther = true; break; }
        }
      }
      body.appendChild(el('p', 'lib-note mine-note', anyOther
        ? '「' + st.filter + '」 소장본을 먼저 보여드려요. 같은 지역 다른 도서관 결과도 함께 나와요.'
        : '「' + st.filter + '」 소장본만 보여드려요.'));
    }

    if (totalWait) {
      body.appendChild(el('p', 'cap-status', st.phase === 'done'
        ? '확인하지 못한 책이 ' + totalWait + '권 있어요. 잠시 뒤 다시 찾아봐 주세요.'
        : '도서관에 확인하는 중… ' + totalWait + '권 남았어요'));

      /* 확인 실패한 책만 모아 다시 조회 — 100권 넘게 한꺼번에 찾을 때
         도서관 서버가 잠깐 버거워하는 경우가 있어, 실패한 책만 골라 다시 물어봅니다. */
      if (st.phase === 'done') {
        var retryFailed = document.createElement('button');
        retryFailed.type = 'button';
        retryFailed.className = 'mini-btn solid';
        retryFailed.style.marginTop = '8px';
        retryFailed.style.height = '38px';
        retryFailed.style.padding = '0 16px';
        retryFailed.style.borderRadius = '12px';
        retryFailed.textContent = '실패한 책만 다시 조회 (' + totalWait + '권)';
        retryFailed.addEventListener('click', function () {
          var keys = Object.keys(st.failed || {});
          var sub = st.items.filter(function (it) { return keys.indexOf(it.key) >= 0; });
          if (!sub.length) return;
          startLibraryLookup(st.rowKey || st.lib, { items: sub });
        });
        body.appendChild(retryFailed);
      }
    }

    var list = el('div', '');
    st.items.forEach(function (it) {
      var copies = st.copies[it.key];
      if (!copies || st.failed[it.key]) {
        var wcard = el('div', 'lib-book');
        var whead = el('div', 'lib-book-head');
        whead.appendChild(libCoverNode(it));
        whead.appendChild(el('div', 'lib-book-title', it.title));
        var gaveUp = !!(copies || st.failed[it.key]);
        whead.appendChild(el('span', 'pill wait', gaveUp ? '확인 실패' : '확인 중'));
        wcard.appendChild(whead);
        if (gaveUp) wcard.appendChild(el('div', 'copy-sub', '도서관 응답을 받지 못했어요. 잠시 뒤 다시 찾아봐 주세요.'));
        list.appendChild(wcard);
        return;
      }

      var av = copies.filter(isCopyAvail);
      if (!av.length) return;   // 대출 중인 책은 아래에 모아서

      /* 정렬: ① 고른 도서관 소장본 → ② 지금 빌릴 수 있는 것 → ③ 제목이 정확한 것 */
      av.sort(function (a, b) { return copySortKey(b, it.title, st.filter) - copySortKey(a, it.title, st.filter); });

      var card = el('div', 'lib-book');
      var head = el('div', 'lib-book-head');
      head.appendChild(libCoverNode(it));
      head.appendChild(el('div', 'lib-book-title', it.title));
      head.appendChild(el('span', 'pill ok', av.length > 1 ? '대출가능 ' + av.length : '대출가능'));
      card.appendChild(head);

      if (st.filter && !av.some(function (c) { return copyIsMine(c.location, st.filter); })) {
        card.appendChild(el('div', 'copy-sub', '고른 도서관 소장 없음 · 인근 분관 소장본'));
      }

      av.slice(0, 4).forEach(function (c) {
        card.appendChild(copyRow(c));
      });
      if (av.length > 4) {
        card.appendChild(el('div', 'copy-sub', '같은 책이 ' + (av.length - 4) + '권 더 있어요'));
      }
      list.appendChild(card);
    });
    body.appendChild(list);

    // 지금은 빌릴 수 없는 책
    var others = [];
    st.items.forEach(function (it) {
      var copies = st.copies[it.key];
      if (!copies || st.failed[it.key]) return;
      if (copies.some(isCopyAvail)) return;
      others.push({ it: it, copies: copies });
    });

    if (others.length) {
      var sep = el('div', 'lib-sep');
      sep.appendChild(el('span', '', '지금은 빌릴 수 없는 책 ' + others.length + '권'));
      body.appendChild(sep);

      /* 여기서도 고른 도서관 소장본이 먼저 오도록 정렬합니다 */
      others.forEach(function (o) {
        o.copies.sort(function (a, b) {
          return copySortKey(b, o.it.title, st.filter) - copySortKey(a, o.it.title, st.filter);
        });
      });
      others.sort(function (a, b) {
        return copySortKey(b.copies[0], b.it.title, st.filter) - copySortKey(a.copies[0], a.it.title, st.filter);
      });

      others.forEach(function (o) {
        var card = el('div', 'lib-book muted');
        var head = el('div', 'lib-book-head');
        head.appendChild(libCoverNode(o.it));
        head.appendChild(el('div', 'lib-book-title', o.it.title));

        var stText = o.copies.length ? String(o.copies[0].status || '') : '';
        if (!o.copies.length) {
          head.appendChild(el('span', 'pill no', '이 도서관에 없음'));
        } else if (/문의/.test(stText)) {
          /* 울산처럼 대출 여부를 알려 주지 않는 곳 */
          head.appendChild(el('span', 'pill wait', '소장정보 확인불가'));
        } else {
          head.appendChild(el('span', 'pill no', shortLibStatus(stText)));
        }
        card.appendChild(head);

        /* 어느 도서관 어느 자료실, 청구기호가 무엇인지 보이게 합니다 */
        if (o.copies.length) {
          o.copies.slice(0, 3).forEach(function (c) { card.appendChild(copyRow(c)); });
          if (o.copies.length > 3) card.appendChild(el('div', 'copy-sub', '같은 책이 ' + (o.copies.length - 3) + '권 더 있어요'));
        }
        body.appendChild(card);
      });
    }

    var note = el('p', 'lib-note',
      '청구기호는 서가에서 책을 찾는 번호예요. 대출 여부는 조회한 순간의 상태라서, 방문 전에 한 번 더 확인하시면 좋아요.');
    body.appendChild(note);
    var siteLink2 = libSiteLink(st);
    if (siteLink2) body.appendChild(siteLink2);
  }

  /* 소장본 한 건이 지금 빌릴 수 있는지.
     도서관이 보내는 status 글자가 '대출가능'인데 available 값이 비어 있는 경우가 있어
     (예: '대출가능\r\n   ') 두 가지를 함께 봅니다. */
  function isCopyAvail(c) {
    if (!c) return false;
    if (c.available) return true;
    var s = String(c.status || '').replace(/\s+/g, ' ').trim();
    return /^대출\s*가능|^비치\s*중/.test(s);
  }

  /* 소장 위치 문자열에 고른 도서관 이름이 들어 있는지 (지역 통합 검색용) */
  function normLocText(s) { return String(s || '').replace(/\s+/g, '').toLowerCase(); }

  /* '국채보상운동기념도서관'처럼 다른 이름으로 표시되는 곳의 별칭 */
  var LIB_ALIAS = {
    '국채보상운동기념도서관': ['국채보상', '중앙'],
    '국채보상운동기념회관': ['국채보상', '중앙'],
    '대구광역시립중앙도서관': ['중앙'],
    '2.28민주운동기념회관': ['2.28', '228'],
    '2.28학생도서관': ['2.28', '228'],
    '구로구립온누리도서관': ['온누리']
  };

  /* 도서관 이름에서 '시립·구립·도서관·분관' 같은 꾸밈말을 뗀 핵심 이름들.
     예) '수성구립파동도서관' → '파동', '강남도서관' → '강남' */
  function libNameVariants(name) {
    var raw = String(name || '');
    /* '국채보상운동기념도서관(중구)'처럼 괄호로 지역을 달아 둔 이름은 괄호를 뗍니다 */
    var flat = raw.replace(/\s+/g, '').replace(/\([^)]*\)/g, '').replace(/\[[^\]]*\]/g, '');
    var out = [];
    function push(v) {
      var n = normLocText(v);
      if (n && n.length >= 2 && out.indexOf(n) < 0) out.push(n);
    }
    push(raw);
    push(flat);
    var core = flat.replace(/(서울특별시|서울시|부산광역시|대구광역시|인천광역시|광주광역시|대전광역시|울산광역시|세종특별자치시|경기도|강원특별자치도|강원도|충청북도|충청남도|전북특별자치도|전라북도|전라남도|경상북도|경상남도|제주특별자치도|제주도)/g, '')
      .replace(/(통합|시립|구립|군립|도립|교육청|평생학습관|문화정보도서관|문화정보|정보도서관|작은도서관|어린이도서관|어린이|청소년|분관|도서관|문고|기념관|회관)/g, '');
    if (core && core !== flat) push(core);
    (LIB_ALIAS[flat] || LIB_ALIAS[raw.replace(/\s+/g, '')] || []).forEach(push);
    return out;
  }

  /* 소장 위치에 붙는 대괄호 이름표 — '[파동]', '[중앙]', '[용학]' */
  function locTagNames(loc) {
    var m = String(loc || '').match(/\[[^\]]{1,14}\]/g) || [];
    return m.map(function (x) { return normLocText(x.replace(/[\[\]]/g, '')); });
  }

  function copyIsMine(loc, name) {
    var a = normLocText(loc);
    if (!a) return false;
    var tags = locTagNames(loc);
    var vars = libNameVariants(name);
    for (var i = 0; i < vars.length; i++) {
      var b = vars[i];
      if (a.indexOf(b) >= 0) return true;
      for (var j = 0; j < tags.length; j++) {
        var t = tags[j];
        if (t && (t.indexOf(b) >= 0 || b.indexOf(t) >= 0)) return true;
      }
    }
    return false;
  }

  /* 고른 도서관 이름을 정렬 기준으로 쓸지 — 통합 항목('… · 18곳')은 쓰지 않습니다 */
  function pickFilterName(info) {
    if (!info) return '';
    var nm = String(info.name || '').trim();
    if (!nm) return '';
    if (info.nw) return nm;                       // 전국 목록의 개별 도서관
    if (info.key === 'daegu-beomeo' || info.key === 'daegu-suseong') return nm;
    return '';
  }

  /* 소장본 정렬 점수: 내 도서관(+4) → 대출가능(+2) → 제목 정확도(0~3 → 높을수록 앞) */
  function copySortKey(c, wantTitle, filterName) {
    if (!c) return 0;
    var score = 0;
    if (filterName && copyIsMine(c.location, filterName)) score += 4;
    if (isCopyAvail(c)) score += 2;
    score += (3 - titleScore(c.title, wantTitle));
    return score;
  }

  /* 소장본 한 건: 청구기호 박스 + 자료실 위치 (나머지 원문 정보는 보여 주지 않습니다) */
  function copyRow(c) {
    var line = el('div', 'copy');

    var box = el('div', 'call-box');
    box.appendChild(el('span', 'call-label', '청구기호'));
    var scroll = el('span', 'call-scroll');
    var call = String(c.call_no || '').trim();
    scroll.appendChild(el('span', 'call' + (call ? '' : ' empty'), call || '청구기호 없음'));
    box.appendChild(scroll);
    line.appendChild(box);

    var loc = cleanLibLoc(c.location);
    if (loc) line.appendChild(el('div', 'copy-loc', loc));
    if (state.lib && state.lib.filter && copyIsMine(c.location, state.lib.filter)) {
      line.appendChild(el('span', 'copy-mine', '내 도서관'));
    }
    return line;
  }

  /* 도서관 응답의 소장 위치 문자열에는 청구기호·등록번호 같은 다른 항목이 붙어 오기도 합니다.
     서가에서 찾는 데 필요한 자료실 이름만 남깁니다. */
  function cleanLibLoc(loc) {
    var s = String(loc || '').replace(/\s+/g, ' ').trim();
    if (!s) return '';
    s = s.replace(/\s*(청구기호|등록번호|대출가능여부|이용대상|매체구분|소장위치|별치기호)\s*[:：].*$/, '');
    s = s.replace(/[·|]\s*$/, '');
    return s.replace(/^[\s·:;,\-]+/, '').replace(/[\s·:;,]+$/, '').trim();
  }

  /* 대출중·예약중 같은 짧은 상태 이름표 */
  function shortLibStatus(status) {
    var s = String(status || '').replace(/\s+/g, ' ').trim();
    if (!s) return '대출중';
    if (/대출\s*불가|대출중|관외/.test(s)) return '대출중';
    if (/예약/.test(s)) return '예약중';
    return s.length > 8 ? s.slice(0, 8) : s;
  }

  function titleScore(copyTitle, want) {
    var a = normKey(copyTitle || ''), b = normKey(want || '');
    if (!a || !b) return 3;
    if (a === b) return 0;
    if (a.indexOf(b) === 0) return 1;
    if (a.indexOf(b) > 0) return 2;
    return 3;
  }

  function libSiteLink(st) {
    var info = libInfo(st.lib);
    /* 누리집 주소를 모르면 엉뚱한 곳으로 보내지 않고 링크를 그리지 않습니다 */
    var base = (st.site || (info ? info.site : '') || '');
    if (!base) return null;
    var a = document.createElement('a');
    a.className = 'lib-site-link';
    a.target = '_blank';
    a.rel = 'noopener';
    a.href = base + encodeURIComponent(st.items.length === 1 ? st.items[0].title : '');
    a.textContent = st.name + ' 사이트에서 직접 보기';
    return a;
  }

  /* ============================================================
     7-3b. 휴관일 — libraries-kr.js 에 실린 휴관일 글을 읽어
           오늘(KST) 문을 닫는지 판단합니다.
     ============================================================ */
  var WEEK_IX = { '일': 0, '월': 1, '화': 2, '수': 3, '목': 4, '금': 5, '토': 6 };
  var WEEK_NAME = ['일', '월', '화', '수', '목', '금', '토'];

  /* 양력 공휴일 (매년 같은 날) */
  var FIXED_HOLIDAYS = { '1-1': 1, '3-1': 1, '5-5': 1, '6-6': 1, '8-15': 1, '10-3': 1, '10-9': 1, '12-25': 1 };

  /* 음력 명절·부처님오신날의 양력 날짜 — 설날·추석은 연휴 사흘 */
  var LUNAR_HOLIDAYS = {
    2025: { seol: ['1-28', '1-29', '1-30'], chuseok: ['10-5', '10-6', '10-7'], buddha: ['5-5'] },
    2026: { seol: ['2-16', '2-17', '2-18'], chuseok: ['9-24', '9-25', '9-26'], buddha: ['5-24'] },
    2027: { seol: ['2-6', '2-7', '2-8'], chuseok: ['9-14', '9-15', '9-16'], buddha: ['5-13'] },
    2028: { seol: ['1-26', '1-27', '1-28'], chuseok: ['10-2', '10-3', '10-4'], buddha: ['5-2'] },
    2029: { seol: ['2-12', '2-13', '2-14'], chuseok: ['9-21', '9-22', '9-23'], buddha: ['5-20'] }
  };

  /* 한국 표준시(KST) 기준 오늘 — 기기 시간대와 상관없이 한국 날짜를 씁니다 */
  function kstToday() {
    var now = new Date();
    var t = new Date(now.getTime() + (now.getTimezoneOffset() * 60000) + 9 * 3600000);
    return { y: t.getFullYear(), m: t.getMonth() + 1, d: t.getDate(), w: t.getDay() };
  }

  function koreanHoliday(t) {
    var key = t.m + '-' + t.d;
    var y = LUNAR_HOLIDAYS[t.y];
    if (y) {
      if (y.seol.indexOf(key) >= 0) return 'seol';
      if (y.chuseok.indexOf(key) >= 0) return 'chuseok';
      if (y.buddha.indexOf(key) >= 0) return 'buddha';
    }
    if (FIXED_HOLIDAYS[key]) return 'fixed';
    return '';
  }

  /* '매주 월·일요일, 매월 첫째·셋째 금요일, 법정공휴일, 설·추석 연휴' 같은
     휴관일 글을 읽어 기계가 쓸 수 있는 모양으로 바꿉니다. */
  function parseClosed(text) {
    var s = String(text || '').replace(/\s*·\s*/g, '·');
    var out = { weekly: [], nth: {}, holiday: false, holidaySun: false, seolChuseok: false, alwaysOpen: false, raw: s };
    if (!s) return out;
    if (s.indexOf('연중무휴') >= 0) { out.alwaysOpen = true; return out; }

    var m = s.match(/매주\s*([일월화수목금토](?:·[일월화수목금토])*)\s*요일/);
    if (m) {
      var ds = m[1].split('·');
      for (var i = 0; i < ds.length; i++) {
        if (WEEK_IX[ds[i]] !== undefined && out.weekly.indexOf(WEEK_IX[ds[i]]) < 0) out.weekly.push(WEEK_IX[ds[i]]);
      }
    }

    var re = /매월\s*((?:첫째|둘째|셋째|넷째|다섯째)(?:·(?:첫째|둘째|셋째|넷째|다섯째))*)\s*([일월화수목금토])\s*요일/g;
    var NUM = { '첫째': 1, '둘째': 2, '셋째': 3, '넷째': 4, '다섯째': 5 };
    var mm;
    while ((mm = re.exec(s)) !== null) {
      var w = WEEK_IX[mm[2]];
      if (w === undefined) continue;
      var arr = mm[1].split('·');
      for (var k = 0; k < arr.length; k++) {
        var n = NUM[arr[k]];
        if (!n) continue;
        if (!out.nth[w]) out.nth[w] = [];
        if (out.nth[w].indexOf(n) < 0) out.nth[w].push(n);
      }
    }

    if (s.indexOf('공휴일') >= 0) out.holiday = true;
    if (/공휴일\s*\(?\s*일요일\s*포함/.test(s)) out.holidaySun = true;
    if (s.indexOf('설·추석') >= 0 || s.indexOf('명절') >= 0) out.seolChuseok = true;
    return out;
  }

  /* 오늘이 이 도서관의 휴관일인가 — KST 날짜·요일·공휴일을 함께 봅니다 */
  function isLibraryClosedToday(closedText) {
    var p = parseClosed(closedText);
    if (!p.raw || p.alwaysOpen) return false;
    if (/임시|폐관/.test(p.raw)) return false;
    var t = kstToday();
    if (p.weekly.indexOf(t.w) >= 0) return true;
    if (p.nth[t.w] && p.nth[t.w].indexOf(Math.ceil(t.d / 7)) >= 0) return true;
    var h = koreanHoliday(t);
    if (p.seolChuseok && (h === 'seol' || h === 'chuseok')) return true;
    if (p.holiday && h) return true;
    if (p.holidaySun && t.w === 0) return true;
    return false;
  }

  /* 화면에 쓸 짧은 휴관일 안내 — '휴관: 매주 월요일, 법정공휴일' */
  function closedNoteText(text) {
    var s = String(text || '').trim();
    if (!s) return '';
    if (/^(임시|폐관)/.test(s)) return s;
    return '휴관: ' + s;
  }

  function closedBadgeNode() {
    return el('span', 'closed-badge', '오늘 휴관');
  }

  /* 도서관 한 곳의 휴관일 줄 (이름 아래·버튼 안·조회 시트 위에서 같이 씁니다) */
  function closedLineNode(info, cls) {
    var line = el('div', cls || 'lr-closed');
    var text = String((info && info.closed) || '').trim();
    if (!text) {
      line.className = (cls || 'lr-closed') + ' unknown';
      line.appendChild(document.createTextNode('휴관일 정보 없음'));
      return line;
    }
    line.appendChild(document.createTextNode(closedNoteText(text)));
    if (isLibraryClosedToday(text)) line.appendChild(closedBadgeNode());
    return line;
  }

  /* ---- 즐겨찾기 도서관 버튼 + 도서관 찾기 시트 ---- */
  function libRegionLabel(info) {
    if (!info) return '';
    if (info.nw) return info.region + (info.sigungu ? ' · ' + info.sigungu : '');
    return info.region;
  }

  function renderLibFavs() {
    var box = $('libFavs');
    if (!box) return;
    box.innerHTML = '';

    if (!state.favs.length) {
      var m = el('p', 'lib-msg', '아직 즐겨찾기 도서관이 없어요. 아래 ＋ 도서관 선택 / 찾기에서 별(★)을 눌러 담아 보세요.');
      box.appendChild(m);
      return;
    }

    state.favs.forEach(function (key) {
      var info = libInfo(key);
      if (!info) return;
      var live = liveOk(info.engine || (info.built ? info.key : ''));
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'lib-btn lib-fav';
      b.setAttribute('data-lib', key);
      b.appendChild(el('span', 'lf-name', (live ? '⭐ ' : '🏛 ') + info.name));
      b.appendChild(el('span', 'lf-sub', libRegionLabel(info) + (live ? '' : ' · 사이트 확인')));
      if (String(info.closed || '').trim()) b.appendChild(closedLineNode(info, 'lf-closed'));
      b.addEventListener('click', function () { startLibraryLookup(key); });
      box.appendChild(b);
    });
  }

  /* 도서관 찾기 목록: 검색어·지역에 맞는 도서관만 골라 냅니다 */
  var PICK_LIMIT = 80;

  function pickMatched(q, region) {
    var out = [];
    var i, info, hay;

    /* 지역 통합 항목(서울도서관·부산 시립 통합 등)을 먼저 */
    for (i = 0; i < LIBS.length; i++) {
      info = LIBS[i];
      if (AGG_HIDDEN[info.key]) continue;
      if (region !== '전체' && info.region !== region) continue;
      hay = (info.name + ' ' + info.region).toLowerCase();
      if (q && hay.indexOf(q) < 0) continue;
      out.push(info);
    }

    /* 전국 시립·구립·군립·도립·교육청 도서관 */
    for (i = 0; i < KR_LIBS.length; i++) {
      info = KR_LIBS[i];
      if (region !== '전체' && info.region !== region) continue;
      hay = (info.name + ' ' + info.region + ' ' + info.sigungu).toLowerCase();
      if (q && hay.indexOf(q) < 0) continue;
      out.push(info);
    }
    return out;
  }

  function renderLibPicker() {
    if ($('libPicker').hidden) return;
    var regs = $('libRegions');
    var list = $('libList');
    if (!regs || !list) return;

    regs.innerHTML = '';
    libRegions().forEach(function (r) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'lib-region' + (state.pickRegion === r ? ' is-on' : '');
      b.textContent = r;
      b.addEventListener('click', function () {
        state.pickRegion = r;
        renderLibPicker();
      });
      regs.appendChild(b);
    });

    list.innerHTML = '';
    var q = state.pickQuery.trim().toLowerCase();

    /* 검색어도 없고 지역도 '전체'면 목록을 길게 늘어놓지 않습니다 */
    if (!q && state.pickRegion === '전체') {
      var hint = el('p', 'lib-msg pick-empty',
        '도서관 이름이나 동네를 입력하면 전국 공공도서관을 찾아 즐겨찾기(★)에 추가할 수 있어요.');
      list.appendChild(hint);
      if (KR_LIBS.length) {
        list.appendChild(el('p', 'lib-msg pick-count', '전국 공공도서관 ' + KR_LIBS.length.toLocaleString('ko-KR') + '곳을 찾아볼 수 있어요.'));
      }
      return;
    }

    var found = pickMatched(q, state.pickRegion);
    if (!found.length) {
      list.appendChild(el('p', 'lib-msg', '찾는 도서관이 없어요. 다른 이름이나 지역으로 찾아보세요.'));
      return;
    }

    if (found.length > PICK_LIMIT) {
      list.appendChild(el('p', 'lib-msg pick-count',
        found.length.toLocaleString('ko-KR') + '곳 중 앞 ' + PICK_LIMIT + '곳만 보여요. 이름이나 구·군을 더 넣어 찾아보세요.'));
    }

    found.slice(0, PICK_LIMIT).forEach(function (info) {
      var engine = String(info.engine || (info.nw ? '' : (info.built ? info.key : '')));
      var live = liveOk(engine);
      var faved = state.favs.indexOf(info.key) >= 0;

      var row = el('div', 'lib-row' + (live ? ' live' : ''));
      var main = el('div', 'lr-main');
      var nm = el('div', 'lr-name', info.name);
      if (info.nw === undefined && !AGG_HIDDEN[info.key]) {
        nm.appendChild(document.createTextNode(' '));
        nm.appendChild(el('span', 'lr-agg', '지역 통합'));
      }
      main.appendChild(nm);
      var sub = el('div', 'lr-region');
      sub.appendChild(document.createTextNode(libRegionLabel(info)));
      if (live) sub.appendChild(el('span', 'lr-badge live', '실시간 조회'));
      else if (!info.site) sub.appendChild(el('span', 'lr-badge', '홈페이지 없음'));
      main.appendChild(sub);
      main.appendChild(closedLineNode(info, 'lr-closed'));

      var star = document.createElement('button');
      star.type = 'button';
      star.className = 'lib-star' + (faved ? ' on' : '');
      star.textContent = '★';
      star.title = '즐겨찾기';
      star.setAttribute('aria-pressed', faved ? 'true' : 'false');
      star.setAttribute('aria-label', info.name + ' 즐겨찾기');
      star.addEventListener('click', function () { toggleFav(info.key); });

      var go;
      if (!live && info.site) {
        go = document.createElement('a');
        go.className = 'lib-go site-go';
        go.href = info.site;
        go.target = '_blank';
        go.rel = 'noopener noreferrer';
        go.textContent = '사이트 연결';
        go.style.textDecoration = 'none';
        go.style.display = 'inline-flex';
        go.style.alignItems = 'center';
        go.style.justifyContent = 'center';
        go.addEventListener('click', function () {
          closeSheet('picker');
        });
      } else {
        go = document.createElement('button');
        go.type = 'button';
        go.className = 'lib-go ' + (live ? 'live-go' : (info.site ? 'site-go' : 'none-go'));
        go.textContent = live ? '바로 조회' : '사이트 연결';
        if (live) go.title = '이 도서관에서 실시간으로 대출 여부를 조회해요';
        if (!live && !info.site) {
          go.disabled = true;
          go.textContent = '정보 없음';
        }
        go.addEventListener('click', function () {
          closeSheet('picker');
          if (live) startLibraryLookup(info.key);
        });
      }

      row.appendChild(main);
      row.appendChild(star);
      row.appendChild(go);
      list.appendChild(row);
    });
  }

  /* ============================================================
     7-4. 캡처 → 글자 읽기(OCR) → 표지 고르기
     ============================================================ */
  var ocrLoader = null;

  function loadTesseract() {
    if (window.Tesseract) return Promise.resolve(window.Tesseract);
    if (ocrLoader) return ocrLoader;
    ocrLoader = new Promise(function (resolve, reject) {
      var s = document.createElement('script');
      s.src = OCR_CDN;
      s.async = true;
      s.onload = function () {
        if (window.Tesseract) resolve(window.Tesseract);
        else reject(new Error('ocr-load'));
      };
      s.onerror = function () {
        ocrLoader = null;
        reject(new Error('ocr-load'));
      };
      document.head.appendChild(s);
    });
    return ocrLoader;
  }

  var capRun = 0;

  function revokeCapUrls() {
    var cap = state.cap;
    if (!cap || !cap.urls) return;
    for (var i = 0; i < cap.urls.length; i++) {
      if (!cap.urls[i]) continue;
      try { URL.revokeObjectURL(cap.urls[i]); } catch (e) {}
    }
    cap.urls = [];
    cap.url = '';
  }

  function clearCapPreview() {
    var single = $('capPreview');
    if (single) { single.hidden = true; single.removeAttribute('src'); }
    var thumbs = $('capThumbs');
    if (thumbs) { thumbs.hidden = true; thumbs.innerHTML = ''; }
  }

  function resetCapture() {
    capRun += 1;
    revokeCapUrls();
    state.cap = { lines: [], picks: [], busy: false, url: '', urls: [], total: 0 };
    clearCapPreview();
  }

  function openCapture() {
    resetCapture();
    $('capStatus').hidden = true;
    $('capStatus').className = 'cap-status';
    $('capBarBox').hidden = true;
    setBar(0);
    $('capTitles').hidden = true;
    $('capRows').innerHTML = '';
    $('capPicks').hidden = true;
    $('capPicks').innerHTML = '';
    $('capManual').hidden = false;
    $('capSearchBtn').disabled = false;
    $('capSearchBtn').textContent = '표지 찾기';
    $('manTitle').value = '';
    $('manAuthor').value = '';
    $('capFile').value = '';
    openSheet('capture');
  }

  function setBar(pct) {
    var bar = $('capBar');
    if (bar) bar.style.width = Math.max(0, Math.min(100, pct)) + '%';
  }

  function capStatus(text, warn) {
    var s = $('capStatus');
    s.hidden = false;
    s.textContent = text;
    s.className = 'cap-status' + (warn ? ' warn' : '');
  }

  /* 줄 하나를 제목 후보로 다듬습니다 (앞 번호·기호·돋보기 아이콘 제거) */
  function cleanOcrLine(text) {
    var l = String(text || '').replace(/\s+/g, ' ').trim();
    l = joinSqueezed(l);
    l = l.replace(/^\d{1,2}\s*[.):]?\s+/, '');
    l = l.replace(/^[\[\(【<|·•\-–—:;,.]+/, '').replace(/[\]\)】>|]+$/, '').trim();
    // 앞뒤에 붙은 깨진 기호·따옴표 정리
    l = l.replace(/^[^0-9A-Za-z가-힣]+/, '').replace(/[^0-9A-Za-z가-힣!?]+$/, '').trim();
    // 기호를 다 걷어 낸 뒤 남은 앞 번호('©8 망한…' → '망한…')
    l = l.replace(/^\d{1,2}\s*[.):]?\s+/, '');
    // 끝에 붙은 돋보기 아이콘 오인식(' Q'·' 요' 등) 정리
    l = l.replace(/\s+[Qq]$/, '').trim();
    l = l.replace(/([가-힣])\s*[Qq]$/, '$1').trim();
    l = l.replace(/([가-힣])\s+[요오으ㅇ]$/, '$1').trim();
    return l.replace(/\s+/g, ' ').trim();
  }

  /* 작성자·옮긴이 표시가 있는 줄 — 서점 상세 화면에서 책 제목 바로 아래에 옵니다 */
  var OCR_AUTHOR_RE = /\((지은이|옮긴이|저자|글|그림|역|엮은이|감수|지음|옮김|편저|공저)\)|지은이|옮긴이/;
  /* 책 정보(저자·출판·가격) 메타 줄 */
  var OCR_META_RE = /(지음|옮김|엮은이|감수|ISBN|정가|판매가|출간|출판사|페이지|절판|품절|쪽\s*\|)/;
  /* 서점·쇼핑몰 화면 문구, 그리고 캡처에 함께 찍힌 이 앱의 안내 문구 */
  var OCR_UI_RE = /(장바구니|구매하기|바로구매|찜하기|선물하기|무료배송|소득공제|국내도서|위시리스트|내\s*책장|읽고\s*싶은|목차|차례|적립|쿠폰|리뷰|한줄평|판매\s*순위|베스트|신간|이벤트|회원가입|로그아웃|로그인\s*(하기|버튼)|카테고리|전체보기|더보기|미리보기|eBook|오디오북|중고\s*매장|반품|교환|배송|주문|결제|마일리지|포인트|검색|담기|닫기|앞표지|표지\s*고르기|골랐|찾을\s*수\s*있어|다르면|직접\s*입력|우리\s*가족\s*책장)/i;
  /* 표지에 인쇄된 홍보 문구(블럽)에 자주 나오는 낱말 — 제목 후보에서 뒤로 밀어 둡니다 */
  var OCR_PROMO_RE = /(신작|화제작|베스트셀러|스릴러|밀리언|추천|완벽한|완결|새로운|새로\s*쓴|이야기|시작된다|시작되다|에디션|개정판|리커버|특별판|한정판|양장|소설|판타지|출간|작가|리뷰|1위|예약\s*판매|단독|선공개)/;

  /* 홍보 문구로 보이는 정도 (0이면 제목다운 줄) */
  function ocrPromoHits(text) {
    var s = String(text || '');
    var n = 0;
    var m = s.match(new RegExp(OCR_PROMO_RE.source, 'g'));
    if (m) n += m.length;
    if (/[,、]/.test(s)) n += 1;
    if (/[!?]/.test(s)) n += 1;
    if (/…|\.{3}/.test(s)) n += 1;
    if (s.split(/\s+/).length > 4) n += 1;
    return n;
  }

  /* 제목으로 쓸 만한 줄인지 (저자·출판 메타, 서점 UI, 깨진 조각 걸러내기) */
  function passesTitleLine(l) {
    if (!l) return false;
    if (l.length < 2 || l.length > 50) return false;
    if (!/[가-힣A-Za-z]/.test(l)) return false;
    if (/[<>]/.test(l)) return false;                       // 검색어·브레드크럼
    var flat = l.replace(/\s+/g, '');                        // OCR이 글자를 띄어 읽은 경우 대비
    if (OCR_UI_RE.test(l) || OCR_UI_RE.test(flat)) return false;
    if (OCR_AUTHOR_RE.test(l) || OCR_AUTHOR_RE.test(flat)) return false;
    if (OCR_META_RE.test(l) || OCR_META_RE.test(flat)) return false;
    if (/[0-9,]+\s*원/.test(l)) return false;               // 가격
    if (/\d{4}[-./]\d{1,2}[-./]\d{1,2}/.test(l)) return false;
    if (/^\d{4}[-./]/.test(l) || /\d{4}년\s*\d{1,2}월/.test(l)) return false;
    // 숫자가 섞인 깨진 조각(표지 그림자·테두리 오인식)은 제외. '82년생 김지영'처럼 짧은 제목은 통과
    var digits = (l.match(/[0-9]/g) || []).length;
    var compact = l.replace(/\s+/g, '').length;
    if (digits >= 3 && compact >= 8 && digits / compact > 0.2) return false;
    // 기호·점·숫자 비율이 높거나, 깨진 짧은 낱말 투성이면 제외
    var cleanChars = (l.match(/[가-힣A-Za-z0-9]/g) || []).length;
    var nonSpace = l.replace(/\s+/g, '').length;
    if (!nonSpace || cleanChars / nonSpace < 0.72) return false;
    if (/\.{3,}|_{2,}|-{2,}|\s[-–—]\s/.test(l)) return false;
    var korCount = (l.match(/[가-힣]/g) || []).length;
    var toks = l.split(/\s+/);
    var oneCharToks = toks.filter(function (t) { return t.length === 1; }).length;
    if (toks.length >= 3 && oneCharToks / toks.length >= 0.6) return false;
    if (korCount < 2 && l.length < 4) return false;
    return true;
  }

  /* Tesseract 결과에서 줄 단위(text·confidence·bbox)만 꺼냅니다. 줄 정보가 없으면 전체 텍스트로 폴백 */
  function ocrLineList(res, pass) {
    var data = (res && res.data) || {};
    var out = [];
    var tag = pass || 'main';
    var lines = data.lines;
    if (lines && lines.length) {
      for (var i = 0; i < lines.length; i++) {
        var ln = lines[i];
        if (!ln || !ln.text) continue;
        out.push({
          text: String(ln.text),
          conf: typeof ln.confidence === 'number' ? ln.confidence : -1,
          bbox: ln.bbox || null,
          pass: tag
        });
      }
      if (out.length) return out;
    }
    var raw = String(data.text || '').split(/\r?\n/);
    for (var j = 0; j < raw.length; j++) out.push({ text: raw[j], conf: -1, bbox: null, pass: tag });
    return out;
  }

  function lineHeightOf(line) {
    var b = line && line.bbox;
    if (!b || typeof b.y0 !== 'number' || typeof b.y1 !== 'number') return 0;
    return Math.abs(b.y1 - b.y0);
  }

  /* 다음 줄이 바로 아래에 붙어 있는지 (줄 간격 확인) */
  function nextLineIsAdjacent(cur, nxt, height) {
    if (!nxt) return false;
    var cb = cur && cur.bbox, nb = nxt.bbox;
    if (!cb || !nb || typeof cb.y1 !== 'number' || typeof nb.y0 !== 'number') return true;
    var gap = nb.y0 - cb.y1;
    var limit = Math.max(24, lineHeightOf(cur) * 2.5);
    if (height > 0) limit = Math.max(limit, height * 0.06);
    return gap <= limit;
  }

  /* 출판사 + 날짜가 함께 있는 줄 (저자 줄이 날짜만 다음 줄로 넘어간 경우 포함) */
  function isPublisherDateLine(t) {
    var s = String(t || '');
    if (!s) return false;
    return /\d{4}\s*[-./년]\s*\d{1,2}/.test(s) && /[가-힣]/.test(s);
  }

  /* 줄 후보 순위: 화면 영역·신뢰도로 거른 뒤, 서점 상세 화면의 제목 자리에 가산점을 줍니다.
     relaxed=true 이면 영역·신뢰도 필터 없이 다시 훑습니다(후보가 하나도 없을 때). */
  function rankOcrLines(rawLines, width, height, relaxed) {
    var lines = rawLines || [];
    var tall = width > 0 && height > 0 && height > width * 1.35;

    // 세로로 긴 '휴대폰 화면 캡처'인지 확인 — 서점 앱·브라우저 문구가 보이거나,
    // 화면비가 아주 길면(2:1 이상 스크린샷) 상·하단 띠를 자릅니다.
    var looksCapture = height > width * 1.85;
    if (tall && !looksCapture) {
      for (var c = 0; c < lines.length; c++) {
        var probe = String(lines[c].text || '').replace(/\s+/g, '');
        if (/(장바구니|구매하기|바로구매|소득공제|찜하기|위시리스트|지은이|옮긴이|github\.io|https?:\/\/|알라딘|교보|예스24)/i.test(probe)) {
          looksCapture = true;
          break;
        }
      }
    }
    var bandTop = (tall && looksCapture) ? height * 0.095 : -1;   // 상태바·검색창·브라우저 바
    var bandBottom = (tall && looksCapture) ? height * 0.88 : -1; // 장바구니·구매·네비게이션 바

    var maxConf = -1;
    var m;
    for (m = 0; m < lines.length; m++) {
      var cf = lines[m].conf;
      if (typeof cf === 'number' && cf > maxConf) maxConf = cf;
    }

    // 글자 크기(줄 높이) 중앙값 — 제목은 보통 본문보다 큽니다
    var heights = [];
    for (m = 0; m < lines.length; m++) {
      var hh = lineHeightOf(lines[m]);
      if (hh > 0) heights.push(hh);
    }
    heights.sort(function (a, b) { return a - b; });
    var medH = heights.length ? heights[Math.floor(heights.length / 2)] : 0;

    var cands = [];
    for (var i = 0; i < lines.length; i++) {
      var L = lines[i];
      var b = L.bbox;
      var y0 = (b && typeof b.y0 === 'number') ? b.y0 : -1;

      if (!relaxed && bandTop >= 0 && y0 >= 0) {
        if (y0 < bandTop) continue;
        if (y0 > bandBottom) continue;
      }
      // 표지 일러스트·배경 잡음으로 나온 저신뢰도 줄은, 고신뢰도 줄이 있을 때만 버립니다.
      if (!relaxed && maxConf >= 55 && typeof L.conf === 'number' && L.conf >= 0 && L.conf < 45) continue;

      var text = cleanOcrLine(L.text);
      if (!passesTitleLine(text)) continue;

      // 2차 패스(흰 글씨 제목)는 제목다운 짧은 줄만 받습니다. 홍보 문구·깨진 줄이 섞이지 않게.
      var topPass = L.pass === 'top';
      if (topPass) {
        if (typeof L.conf !== 'number' || L.conf < 60) continue;
        if (ocrPromoHits(text) > 0) continue;
        if (text.replace(/\s+/g, '').length > 16) continue;
      }

      var prevRaw = i > 0 ? (lines[i - 1].text || '') : '';
      var prev2Raw = i > 1 ? (lines[i - 2].text || '') : '';
      var nextRaw = i + 1 < lines.length ? (lines[i + 1].text || '') : '';
      var next2Raw = i + 2 < lines.length ? (lines[i + 2].text || '') : '';
      var prevFlat = prevRaw.replace(/\s+/g, '');
      var prev2Flat = prev2Raw.replace(/\s+/g, '');
      var nextFlat = nextRaw.replace(/\s+/g, '');
      var next2Flat = next2Raw.replace(/\s+/g, '');

      // 서점 상세 화면의 제목 자리: '소득공제' 바로 아래, 또는 '(지은이)/(옮긴이)' 줄 바로 위
      var bonus = 0;
      if (/소득공제/.test(prevFlat) || /소득공제/.test(prev2Flat)) bonus += 100;
      if (OCR_AUTHOR_RE.test(nextFlat) && nextLineIsAdjacent(L, lines[i + 1], height)) bonus += 120;
      else if (OCR_AUTHOR_RE.test(next2Flat) && nextLineIsAdjacent(L, lines[i + 2], height)) bonus += 90;
      else if (isPublisherDateLine(nextFlat) && nextLineIsAdjacent(L, lines[i + 1], height)) bonus += 90;
      // 상단 흰 글씨 패스에서 깨끗하게 읽힌 줄 — 표지 제목일 가능성이 높습니다
      if (topPass) bonus += 34;

      cands.push({
        idx: i,
        text: text,
        conf: L.conf,
        y: y0,
        h: lineHeightOf(L),
        bonus: bonus,
        top: topPass,
        kor: (text.match(/[가-힣]/g) || []).length,
        toks: text.split(/\s+/)
      });
    }

    // 줄 번호별 가산점 — 바로 위 줄이 '제목 자리'인 짧은 배지(소득공제·예약판매 등)를 가려내기 위해
    var bonusByIdx = {};
    for (var q = 0; q < cands.length; q++) bonusByIdx[cands[q].idx] = cands[q].bonus;

    for (var s = 0; s < cands.length; s++) {
      var it = cands[s];
      var score = 10 + Math.min(it.kor, 10) * 1.2 + it.bonus;
      var promo = ocrPromoHits(it.text);

      // 표지 홍보 카피(블럽)는 지우지 않고 뒤로만 밀어 둡니다
      if (it.toks.length > 3) score -= (it.toks.length - 3) * 6;
      score -= Math.min(30, promo * 9);

      // 짧고 깔끔한 명사형 제목은 앞으로
      if (!promo && it.toks.length <= 3 && it.text.replace(/\s+/g, '').length <= 14) score += 16;

      if (medH > 0 && it.h >= medH * 1.35) score += 10;
      if (typeof it.conf === 'number' && it.conf >= 0 && it.conf < 60) score -= 6;
      // 제목 바로 위의 짧은 배지 줄은 제목 후보에서 뒤로 밀어 둡니다
      if (bonusByIdx[it.idx + 1] >= 100 && it.text.replace(/\s+/g, '').length <= 4) score -= 60;
      it.score = score;
    }

    cands.sort(function (a, b2) { return b2.score - a.score; });
    var out = [], seen = {};
    for (var k = 0; k < cands.length; k++) {
      var key = cands[k].text.replace(/[^0-9a-z가-힣]/g, '').toLowerCase();
      if (!key || seen[key]) continue;
      seen[key] = 1;
      out.push(cands[k]);
      if (out.length >= 8) break;
    }
    return out;
  }

  /* 여러 줄 텍스트만 있을 때 (줄 위치 정보가 없을 때) 쓰는 예전 경로 */
  function titlesFromText(text) {
    var raw = String(text || '').split(/\r?\n/).map(function (t) {
      return { text: t, conf: -1, bbox: null };
    });
    return rankOcrLines(raw, 0, 0, false).map(function (x) { return x.text; });
  }

  /* OCR에 넘길 캔버스와 그 크기를 함께 돌려줍니다 (줄 위치를 화면 비율로 따지기 위해) */
  function preprocessOcrImage(file) {
    return new Promise(function (resolve) {
      var img = new Image();
      var objUrl = '';
      try { objUrl = URL.createObjectURL(file); } catch (e) { resolve({ canvas: file, width: 0, height: 0 }); return; }
      img.onload = function () {
        try {
          var w = img.naturalWidth || img.width || 0;
          var h = img.naturalHeight || img.height || 0;
          if (!w || !h) { URL.revokeObjectURL(objUrl); resolve({ canvas: file, width: 0, height: 0 }); return; }
          var scale = w < 1200 ? Math.min(2.2, 1600 / w) : (w > 2000 ? 2000 / w : 1);
          var cw = Math.round(w * scale);
          var ch = Math.round(h * scale);
          var canvas = document.createElement('canvas');
          canvas.width = cw;
          canvas.height = ch;
          var ctx = canvas.getContext('2d');
          ctx.fillStyle = '#ffffff';
          ctx.fillRect(0, 0, cw, ch);
          if ('filter' in ctx) ctx.filter = 'grayscale(1) contrast(1.35)';
          ctx.drawImage(img, 0, 0, cw, ch);
          URL.revokeObjectURL(objUrl);
          resolve({ canvas: canvas, width: cw, height: ch });
        } catch (e) {
          try { URL.revokeObjectURL(objUrl); } catch (e2) {}
          resolve({ canvas: file, width: 0, height: 0 });
        }
      };
      img.onerror = function () {
        try { URL.revokeObjectURL(objUrl); } catch (e) {}
        resolve({ canvas: file, width: 0, height: 0 });
      };
      img.src = objUrl;
    });
  }

  /* ------------------------------------------------------------
     흰 글씨 제목용 2차 패스
     밝은/색깔 배경 위에 흰 글씨로 쓴 표지 제목은 전체 이미지 OCR에서 잘 놓칩니다.
     상단 영역만 잘라 확대하고, 밝은 픽셀(흰 글씨)만 진하게 남긴 캔버스로 한 번 더 읽습니다.
     ------------------------------------------------------------ */
  var OCR_TOP_CROPS = [
    { name: 'top',    x0: 0.08, x1: 0.92, y0: 0.06, y1: 0.34, px: 1500, mask: 182 },
    { name: 'center', x0: 0.22, x1: 0.78, y0: 0.14, y1: 0.46, px: 1600, mask: 170 }
  ];

  /* 잘라 낸 영역을 확대하고 밝은 글씨만 남긴 캔버스를 만듭니다 (읽을 수 없으면 null) */
  function ocrTopCropCanvas(src, spec) {
    if (!src || !src.canvas || !src.width || !src.height) return null;
    if (!src.canvas.getContext) return null;
    var sx = Math.round(src.width * spec.x0);
    var sy = Math.round(src.height * spec.y0);
    var sw = Math.max(1, Math.round(src.width * (spec.x1 - spec.x0)));
    var sh = Math.max(1, Math.round(src.height * (spec.y1 - spec.y0)));
    var k = spec.px / sw;
    if (k > 3) k = 3;
    if (k < 0.6) k = 0.6;
    var cw = Math.round(sw * k);
    var ch = Math.round(sh * k);
    var c = document.createElement('canvas');
    c.width = cw;
    c.height = ch;
    var ctx = c.getContext('2d');
    if (!ctx) return null;
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, cw, ch);
    if ('filter' in ctx) ctx.filter = 'grayscale(1) contrast(1.2)';
    ctx.drawImage(src.canvas, sx, sy, sw, sh, 0, 0, cw, ch);
    if ('filter' in ctx) ctx.filter = 'none';
    try {
      var d = ctx.getImageData(0, 0, cw, ch);
      var p = d.data;
      var th = spec.mask;
      var span = Math.max(1, 255 - th);
      for (var i = 0; i < p.length; i += 4) {
        var lum = 0.299 * p[i] + 0.587 * p[i + 1] + 0.114 * p[i + 2];
        var t = (lum - th) / span;
        if (t < 0) t = 0; else if (t > 1) t = 1;
        var v = Math.round(255 - t * 255);
        p[i] = p[i + 1] = p[i + 2] = v;
        p[i + 3] = 255;
      }
      ctx.putImageData(d, 0, 0);
    } catch (e) {
      return null;   // 캔버스 픽셀을 읽을 수 없으면 2차 패스는 건너뜁니다
    }
    return { canvas: c, sx: sx, sy: sy, scale: k };
  }

  /* 2차 패스 줄의 좌표를 원본 캔버스 기준으로 되돌립니다 */
  function ocrFrameLines(lines, frame, pass) {
    var out = [];
    for (var i = 0; i < lines.length; i++) {
      var l = lines[i];
      var b = l.bbox;
      out.push({
        text: l.text,
        conf: l.conf,
        pass: pass,
        bbox: (b && typeof b.x0 === 'number') ? {
          x0: frame.sx + b.x0 / frame.scale,
          y0: frame.sy + b.y0 / frame.scale,
          x1: frame.sx + b.x1 / frame.scale,
          y1: frame.sy + b.y1 / frame.scale
        } : null
      });
    }
    return out;
  }

  /* 첫 번째 읽기 결과가 이미 깔끔한 제목이면 2차 패스는 건너뜁니다 (사진이 여러 장일 때 느려지지 않게) */
  function needsTopPass(ranked) {
    if (!ranked || !ranked.length) return true;
    var best = ranked[0];
    if (best.bonus >= 90) return false;                             // 서점 상세 화면의 제목 자리
    if (best.toks.length > 3) return true;
    if (ocrPromoHits(best.text) > 0) return true;
    return !(typeof best.conf === 'number' && best.conf >= 70);     // 짧고 홍보문구 없고 믿을 만하면 그대로
  }

  /* 사진 한 장 → 제목 후보 줄. 전체 이미지를 읽고, 상단 흰 글씨 영역을 한 번 더 읽어 합칩니다.
     setStage(0..n) 로 진행률 단계를 알려 줍니다. */
  function readCaptureImage(worker, file, setStage) {
    return preprocessOcrImage(file).then(function (src) {
      if (!src || !src.canvas || !src.width || !src.height) {
        return worker.recognize(src.canvas || file).then(function (res) {
          return rankOcrLines(ocrLineList(res), 0, 0, false);
        });
      }
      if (setStage) setStage(0);
      return worker.recognize(src.canvas).then(function (res) {
        var all = ocrLineList(res, 'main');
        var first = rankOcrLines(all, src.width, src.height, false);
        if (!first.length) first = rankOcrLines(all, src.width, src.height, true);
        if (!needsTopPass(first)) return first;
        var frames = [];
        for (var i = 0; i < OCR_TOP_CROPS.length; i++) {
          var f = ocrTopCropCanvas(src, OCR_TOP_CROPS[i]);
          if (f) frames.push(f);
        }
        var chain = Promise.resolve();
        for (var j = 0; j < frames.length; j++) {
          (function (frame, step) {
            chain = chain.then(function () {
              if (setStage) setStage(step);
              return worker.recognize(frame.canvas).then(function (r2) {
                all = all.concat(ocrFrameLines(ocrLineList(r2, 'top'), frame, 'top'));
              }).catch(function () {});
            });
          })(frames[j], j + 1);
        }
        return chain.then(function () {
          var ranked = rankOcrLines(all, src.width, src.height, false);
          if (!ranked.length) ranked = rankOcrLines(all, src.width, src.height, true);
          return ranked;
        });
      });
    });
  }

  /* OCR 이 한글을 한 글자씩 띄어 읽은 것을 붙입니다: '물 고 기 는' → '물고기는' */
  function joinSqueezed(line) {
    var toks = String(line).split(' ');
    var out = [], run = [];
    function flush() {
      if (run.length >= 2) out.push(run.join(''));
      else for (var k = 0; k < run.length; k++) out.push(run[k]);
      run = [];
    }
    for (var i = 0; i < toks.length; i++) {
      if (/^[가-힣]$/.test(toks[i])) run.push(toks[i]);
      else { flush(); out.push(toks[i]); }
    }
    flush();
    return out.join(' ');
  }

  /* '불편한 편의점 / 김호연' → 제목과 저자 */
  function splitTitleAuthor(line) {
    var parts = String(line).split(/\s*[/|]\s*/);
    if (parts.length >= 2 && parts[1].trim().length > 0 && parts[1].trim().length <= 40) {
      return { title: parts[0].trim(), author: parts[1].trim() };
    }
    return { title: String(line).trim(), author: '' };
  }

  /* 여러 장을 올리면 미리보기 썸네일을 나란히 보여 줍니다 */
  function setCapturePreviews(list) {
    clearCapPreview();
    revokeCapUrls();

    var urls = [];
    for (var i = 0; i < list.length; i++) {
      var url = '';
      try { url = URL.createObjectURL(list[i]); } catch (e) { url = ''; }
      urls.push(url);
    }
    if (state.cap) { state.cap.urls = urls; state.cap.url = urls[0] || ''; }
    if (!urls.length) return;

    var single = $('capPreview');
    if (list.length === 1) {
      if (single && urls[0]) { single.src = urls[0]; single.hidden = false; }
      return;
    }

    var thumbs = $('capThumbs');
    if (!thumbs) return;
    for (var j = 0; j < urls.length; j++) {
      var cell = el('div', 'cap-thumb');
      if (urls[j]) {
        var img = document.createElement('img');
        img.src = urls[j];
        img.alt = '올린 캡처 ' + (j + 1) + '장';
        cell.appendChild(img);
      }
      cell.appendChild(el('span', 'cap-thumb-no', String(j + 1)));
      thumbs.appendChild(cell);
    }
    thumbs.hidden = false;
  }

  var CAP_PER_PHOTO = 3;   // 여러 장일 때 사진 한 장에서 남길 후보 줄 수
  var CAP_DEFAULT_ON = 1;  // 사진 한 장에서 기본으로 골라 둘 줄 수 (가장 유력한 한 줄)
  var CAP_LINES_MAX = 12;  // 합친 목록의 최대 줄 수

  /* 사진마다 상위 후보 줄을 남기고, 중복을 빼고 순서대로 합칩니다.
     photoLines: 사진별 후보 배열([{text, score}]) */
  function mergeCaptureLines(photoLines, total) {
    var per = total > 1 ? CAP_PER_PHOTO : 8;
    var seen = {};
    var out = [];
    for (var i = 0; i < photoLines.length; i++) {
      var lines = photoLines[i] || [];
      if (lines.length > per) lines = lines.slice(0, per);
      var keptFromPhoto = 0;
      for (var j = 0; j < lines.length; j++) {
        var text = lines[j] && lines[j].text ? lines[j].text : '';
        var key = text.replace(/[^0-9a-z가-힣]/g, '').toLowerCase();
        if (!key || seen[key]) continue;
        seen[key] = 1;
        out.push({ text: text, on: keptFromPhoto < CAP_DEFAULT_ON, photo: i + 1 });
        keptFromPhoto += 1;
        if (out.length >= CAP_LINES_MAX) return out;
      }
    }
    return out;
  }

  function handleCaptureFiles(files) {
    if (!state.cap) state.cap = { lines: [], picks: [], busy: false, url: '', urls: [], total: 0 };
    if (state.cap.busy) return;

    var list = [];
    for (var i = 0; i < (files ? files.length : 0); i++) {
      var f = files[i];
      if (!f) continue;
      if (f.type && !/^image\//i.test(f.type)) continue;
      list.push(f);
    }
    if (!list.length) return;

    capRun += 1;
    var run = capRun;
    function alive() { return run === capRun && !!state.cap; }

    setCapturePreviews(list);
    state.cap.busy = true;
    state.cap.total = list.length;
    state.cap.lines = [];
    state.cap.picks = [];
    $('capTitles').hidden = true;
    $('capRows').innerHTML = '';
    $('capPicks').hidden = true;
    $('capPicks').innerHTML = '';
    $('capManual').hidden = false;
    $('capBarBox').hidden = false;
    $('capSearchBtn').disabled = false;
    $('capSearchBtn').textContent = '표지 찾기';
    setBar(2);
    capStatus(list.length > 1
      ? list.length + '장을 차례로 읽는 중… 처음 한 번은 준비에 조금 걸려요.'
      : '글자를 읽는 중… 처음 한 번은 준비에 조금 걸려요.');

    var activeIndex = 0;
    var capLabel = '';
    function capProgress(pct) {
      pct = Math.max(0, Math.min(100, pct || 0));
      var total = list.length;
      var overall = Math.round(((activeIndex + pct / 100) / total) * 100);
      setBar(Math.min(99, overall));
      if (!alive()) return;
      if (total > 1) {
        capStatus('글자 읽는 중… (' + (activeIndex + 1) + '/' + total + '장 · ' + Math.round(pct) + '%)');
      } else if (pct > 0) {
        capStatus((capLabel || '글자를 읽는 중…') + ' ' + Math.round(pct) + '%');
      }
    }

    var texts = [];
    var failed = 0;

    // 단계별 진행률: 전체 이미지 55%, 상단 흰 글씨 패스 25%·20%
    var OCR_STAGES = [[0, 0.55], [0.55, 0.25], [0.8, 0.2]];
    var ocrStage = 0;

    loadTesseract().then(function (T) {
      return T.createWorker('kor', 1, {
        workerPath: OCR_PATHS.workerPath,
        corePath: OCR_PATHS.corePath,
        langPath: OCR_PATHS.langPath,
        logger: function (m) {
          if (!m) return;
          if (m.status === 'recognizing text') {
            var st = OCR_STAGES[ocrStage] || OCR_STAGES[0];
            capProgress((st[0] + (m.progress || 0) * st[1]) * 100);
          } else if (m.progress) {
            capProgress(Math.min(30, m.progress * 30));
          }
        }
      });
    }).then(function (worker) {
      var chain = Promise.resolve();
      list.forEach(function (file, idx) {
        chain = chain.then(function () {
          if (!alive()) return;
          activeIndex = idx;
          ocrStage = 0;
          capLabel = '';
          capProgress(0);
          return readCaptureImage(worker, file, function (stage) {
            ocrStage = stage;
            capLabel = stage > 0 ? '제목 글씨를 한 번 더 보는 중…' : '';
          }).then(function (ranked) {
            texts[idx] = ranked || [];
            capProgress(100);
          }).catch(function () {
            texts[idx] = [];
            failed += 1;
          });
        });
      });
      return chain.then(function () {
        try { worker.terminate(); } catch (e) {}
      });
    }).then(function () {
      if (!alive()) return;
      state.cap.busy = false;
      setBar(100);
      var merged = mergeCaptureLines(texts, list.length);
      state.cap.lines = merged;
      renderCaptureLines();
      if (!merged.length) {
        $('capBarBox').hidden = true;
        capStatus('글자를 알아보지 못했어요. 아래에 제목을 입력하고 [표지 찾아 담기]를 눌러 주세요.', true);
        return;
      }
      $('capTitles').hidden = false;
      var msg = list.length > 1
        ? list.length + '장에서 책 제목으로 보이는 줄 ' + merged.length + '개를 골랐어요. 틀린 줄은 빼고 [표지 찾기]를 눌러 주세요.'
        : '책 제목으로 보이는 줄을 골랐어요. 다르면 아래에서 직접 입력해 표지를 찾을 수 있어요.';
      if (failed) msg += ' (' + failed + '장은 읽지 못했어요)';
      capStatus(msg);
    }).catch(function () {
      if (!alive()) return;
      state.cap.busy = false;
      $('capBarBox').hidden = true;
      capStatus('글자를 읽지 못했어요. 인터넷 연결을 확인하거나, 아래에 제목을 직접 입력해 주세요.', true);
    });
  }

  function renderCaptureLines() {
    var box = $('capRows');
    box.innerHTML = '';
    var lines = state.cap ? state.cap.lines : [];
    lines.forEach(function (row, idx) {
      var wrap = el('div', 'cap-row');
      var chk = el('button', 'cap-check' + (row.on ? ' on' : ''), '✓');
      chk.type = 'button';
      chk.setAttribute('aria-label', '이 책 고르기');
      chk.addEventListener('click', function () {
        row.on = !row.on;
        renderCaptureLines();
      });

      var input = document.createElement('input');
      input.className = 'cap-input';
      input.type = 'text';
      input.value = row.text;
      input.maxLength = 200;
      input.setAttribute('aria-label', '인식된 책 제목');
      input.addEventListener('input', function () { row.text = input.value; });

      wrap.appendChild(chk);
      wrap.appendChild(input);
      box.appendChild(wrap);
    });
    var picked = lines.filter(function (l) { return l.on && l.text.trim(); }).length;
    $('capSearchBtn').textContent = picked ? '표지 찾기 (' + picked + '권)' : '표지 찾기';
    $('capSearchBtn').disabled = !picked;
  }

  function searchCoversForLines() {
    var lines = (state.cap ? state.cap.lines : [])
      .filter(function (l) { return l.on && l.text.trim(); })
      .map(function (l) { return l.text.trim(); });
    if (!lines.length) return;
    if (lines.length > 12) {
      toast('한 번에 12권까지 표지를 찾아요. 나머지는 다음에 담아 주세요');
      lines = lines.slice(0, 12);
    }

    $('capSearchBtn').disabled = true;
    $('capBarBox').hidden = false;
    setBar(4);
    capStatus('표지를 찾는 중… (0/' + lines.length + ')');

    var picks = lines.map(function (t) { return { line: t, candidates: [], sel: 0, done: false }; });
    state.cap.picks = picks;
    var idx = 0;

    function next() {
      if (idx >= picks.length) {
        setBar(100);
        capStatus('쓸 표지를 골라 주세요. 그냥 담아도 됩니다.');
        $('capTitles').hidden = true;
        $('capBarBox').hidden = true;
        renderCapturePicks();
        return;
      }
      var p = picks[idx];
      capStatus('표지를 찾는 중… (' + (idx + 1) + '/' + picks.length + ')');
      setBar(Math.round(((idx + 0.5) / picks.length) * 100));

      var hint = splitTitleAuthor(p.line);
      searchServer(hint.title).then(function (list) {
        var top = rankResults(list || [], hint.title).slice(0, 4);
        p.candidates = top.map(function (b) {
          return { title: b.title, author: b.author, cover: b.cover };
        });
        p.sel = p.candidates.length ? 0 : -1;
      }).catch(function () {
        p.candidates = [];
        p.sel = -1;
      }).then(function () {
        p.done = true;
        idx += 1;
        next();
      });
    }
    next();
  }

  function renderCapturePicks() {
    var box = $('capPicks');
    box.innerHTML = '';
    box.hidden = false;
    $('capManual').hidden = true;

    var picks = state.cap ? state.cap.picks : [];
    picks.forEach(function (p) {
      var block = el('div', 'pick-block');
      var head = el('div', 'pick-title');
      head.style.display = 'flex';
      head.style.alignItems = 'center';
      head.style.justifyContent = 'space-between';
      head.style.gap = '8px';
      var headText = el('span', '', p.line);
      headText.style.flex = '1';
      headText.style.minWidth = '0';
      var drop = el('button', 'rate-clear', '빼기');
      drop.type = 'button';
      drop.style.flex = 'none';
      drop.addEventListener('click', function () {
        state.cap.picks = state.cap.picks.filter(function (x) { return x !== p; });
        if (!state.cap.picks.length) {
          $('capPicks').hidden = true;
          $('capPicks').innerHTML = '';
          $('capTitles').hidden = false;
          $('capManual').hidden = false;
          capStatus('담을 책이 없어요. 줄을 다시 골라 주세요.');
          return;
        }
        renderCapturePicks();
      });
      head.appendChild(headText);
      head.appendChild(drop);
      block.appendChild(head);
      var row = el('div', 'pick-row');

      p.candidates.forEach(function (c, ci) {
        var btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'pick' + (p.sel === ci ? ' on' : '');
        btn.setAttribute('aria-label', (c.title || p.line) + ' 표지 고르기');
        var cover = document.createElement('span');
        cover.className = 'book-cover';
        paintCover(cover, c);
        btn.appendChild(cover);
        btn.addEventListener('click', function () {
          p.sel = (p.sel === ci) ? -1 : ci;
          renderCapturePicks();
        });
        row.appendChild(btn);
      });

      var none = el('button', 'pick-none' + (p.sel === -1 ? ' on' : ''), '표지 없이\n담기');
      none.type = 'button';
      none.addEventListener('click', function () {
        p.sel = -1;
        renderCapturePicks();
      });
      row.appendChild(none);

      block.appendChild(row);
      box.appendChild(block);
    });

    var actions = el('div', 'sheet-actions');
    actions.style.marginTop = '16px';
    var addBtn = document.createElement('button');
    addBtn.type = 'button';
    addBtn.className = 'btn primary';
    addBtn.textContent = '위시리스트에 담기 (' + picks.length + '권)';
    addBtn.addEventListener('click', commitCapturePicks);
    actions.appendChild(addBtn);
    box.appendChild(actions);
  }

  function commitCapturePicks() {
    var picks = state.cap ? state.cap.picks : [];
    var added = 0, skipped = 0;
    var have = {};
    state.wish.forEach(function (w) { have[normKey(w.title)] = 1; });

    picks.forEach(function (p) {
      var c = (p.sel >= 0 && p.candidates[p.sel]) ? p.candidates[p.sel] : null;
      var hint = splitTitleAuthor(p.line);
      var title = (c && c.title) ? c.title : hint.title;
      var author = (c && c.author) ? c.author : hint.author;
      var key = normKey(title);
      if (have[key]) { skipped += 1; return; }
      have[key] = 1;
      addWishItem({
        title: title,
        author: author,
        cover: c ? c.cover : '',
        summary: c ? (c.summary || '') : '',
        source: 'capture'
      }, true);
      added += 1;
    });

    closeSheet('capture');
    switchTab('wish');
    render();
    if (added && skipped) toast(added + '권 담았어요 (' + skipped + '권은 이미 있어요)');
    else if (added) toast(added + '권 담았어요');
    else if (skipped) toast('이미 다 담겨 있어요');
  }

  function searchCoversForManual() {
    var title = $('manTitle').value.trim();
    var author = $('manAuthor').value.trim();
    if (!title) { $('manTitle').focus(); return; }
    var query = author ? (title + ' ' + author) : title;
    state.cap = state.cap || { busy: false, url: '', lines: [], picks: [] };
    state.cap.lines = [{ text: query, on: true }];
    searchCoversForLines();
  }

  function addManualWish() {
    var title = $('manTitle').value.trim();
    var author = $('manAuthor').value.trim();
    if (!title) { $('manTitle').focus(); return; }
    var key = normKey(title);
    var dup = state.wish.some(function (w) { return normKey(w.title) === key; });
    if (dup) { toast('이미 담겨 있어요'); return; }
    $('manTitle').value = '';
    $('manAuthor').value = '';
    addWishItem({ title: title, author: author, source: 'manual' }, true);
    closeSheet('capture');
    switchTab('wish');
    render();
    toast('위시리스트에 담았어요');
  }

  function switchTab(tab) {
    state.tab = tab === 'wish' ? 'wish' : 'shelf';
    try { localStorage.setItem(KEYS.tab, state.tab); } catch (e) {}
    state.query = '';
    $('searchInput').value = '';
    $('searchClear').hidden = true;
    render();
  }

  /* ============================================================
     8. 시트 열고 닫기
     ============================================================ */
  function openSheet(name) {
    var el = $(SHEET_IDS[name]);
    if (!el) return;
    el.hidden = false;
    document.body.classList.add('sheet-open');
  }

  function closeSheet(name) {
    var el = $(SHEET_IDS[name]);
    if (el) el.hidden = true;
    var anyOpen = false;
    for (var k in SHEET_IDS) {
      var s = $(SHEET_IDS[k]);
      if (s && !s.hidden) anyOpen = true;
    }
    if (!anyOpen) document.body.classList.remove('sheet-open');
    if (name === 'book') {
      // 삭제 확인(두 번 누르기) 상태는 창을 닫으면 풀립니다.
      state.deleteArmed = false;
      var del = $('dDelete');
      del.classList.remove('armed');
      del.textContent = '삭제';
    }
    if (name === 'wish') {
      state.wishDeleteArmed = false;
      state.wishOpenId = null;
      $('wDelete').classList.remove('armed');
      $('wDelete').textContent = '빼기';
    }
    if (name === 'capture') {
      // 읽는 중이던 사진이 있으면 결과를 버리고, 미리보기 blob 주소를 정리합니다.
      capRun += 1;
      revokeCapUrls();
      state.cap = null;
      clearCapPreview();
    }
    if (name === 'lib') {
      state.lib = null;
      state.libSeq += 1;
    }
  }

  function closeAllSheets() {
    for (var k in SHEET_IDS) closeSheet(k);
  }

  /* ============================================================
     9. 상세 / 기록
     ============================================================ */
  function openBook(mode, book) {
    state.mode = mode;
    state.editId = mode === 'edit' ? book.id : null;
    state.editCreatedAt = book.created_at || '';
    state.tmpCover = book.cover || '';
    state.rating = (book.rating === null || book.rating === undefined) ? null : Number(book.rating);
    state.deleteArmed = false;

    $('bookSheetTitle').textContent = mode === 'edit' ? '책 기록' : '새 책';
    $('dTitle').value = book.title || '';
    $('dAuthor').value = book.author || '';
    $('dDate').value = book.date || todayYmd();
    $('dReview').value = book.review || '';
    $('dSummary').value = book.summary || '';
    $('dCoverUrl').value = /^https?:/i.test(book.cover || '') ? book.cover : '';
    $('coverTools').hidden = true;

    var del = $('dDelete');
    del.hidden = mode !== 'edit';
    del.classList.remove('armed');
    del.textContent = '삭제';

    $('dToWish').hidden = mode !== 'edit';

    $('dSave').textContent = mode === 'edit' ? '저장' : '독서완료에 꽂기';

    updateReviewCount();
    updateSummaryCount();
    paintDetailCover();
    paintStars();
    openSheet('book');
  }

  function paintDetailCover() {
    paintCover($('dCoverBox'), {
      cover: state.tmpCover,
      title: $('dTitle').value.trim(),
      author: $('dAuthor').value.trim()
    });
  }

  function updateReviewCount() {
    var n = $('dReview').value.length;
    $('dReviewCount').textContent = n + '/200';
  }

  function updateSummaryCount() {
    var n = $('dSummary').value.length;
    $('dSummaryCount').textContent = n + '/300';
  }

  function saveBook() {
    var title = $('dTitle').value.trim();
    if (!title) {
      toast('책 제목을 먼저 넣어 주세요');
      $('dTitle').focus();
      return;
    }
    var author = $('dAuthor').value.trim();
    var review = $('dReview').value.trim();
    var summary = $('dSummary').value.trim();
    var cover = state.tmpCover || makeDefaultCover(title, author);
    var isNew = state.mode !== 'edit';

    var book = {
      id: state.editId || uuid(),
      title: title,
      author: author,
      cover: cover,
      date: $('dDate').value || todayYmd(),
      rating: state.rating,
      review: review,
      summary: summary,
      created_at: isNew ? new Date().toISOString() : (state.editCreatedAt || new Date().toISOString())
    };

    upsertLocal(book);
    render();
    closeSheet('book');
    toast(isNew ? '독서완료에 옮겼어요' : '저장했어요');
  }

  function upsertLocal(book) {
    var found = false;
    for (var i = 0; i < state.books.length; i++) {
      if (state.books[i].id === book.id) { state.books[i] = book; found = true; break; }
    }
    if (!found) state.books.unshift(book);
    cacheBooks();
  }

  function removeLocal(id) {
    state.books = state.books.filter(function (b) { return b.id !== id; });
    cacheBooks();
  }

  function deleteBook() {
    var btn = $('dDelete');
    if (!state.deleteArmed) {
      state.deleteArmed = true;
      btn.classList.add('armed');
      btn.textContent = '정말 삭제할까요?';
      return;
    }

    var id = state.editId;
    state.deleteArmed = false;
    removeLocal(id);
    render();
    closeSheet('book');
    toast('독서완료에서 뺐어요');
  }

  /* 독서완료에 꽂힌 책을 위시리스트로 되돌립니다 (잘못 '읽음'한 책 살리기) */
  function moveBookToWishlist() {
    var id = state.editId;
    if (!id) return;
    var book = null;
    for (var i = 0; i < state.books.length; i++) {
      if (state.books[i].id === id) { book = state.books[i]; break; }
    }
    if (!book) { toast('책을 찾지 못했어요'); return; }

    var title = $('dTitle').value.trim() || book.title;
    var author = $('dAuthor').value.trim() || book.author || '';
    var dup = null;
    for (var j = 0; j < state.wish.length; j++) {
      if (normKey(state.wish[j].title) === normKey(title)) { dup = state.wish[j]; break; }
    }

    removeLocal(id);
    if (!dup) {
      var item = {
        id: uuid(),
        title: title,
        author: author,
        cover: book.cover || '',
        memo: '',
        summary: String(book.summary || ''),
        source: 'shelf-undo',
        created_at: new Date().toISOString()
      };
      state.wish.unshift(item);
      cacheWish();
    }

    closeSheet('book');
    switchTab('wish');
    render();
    toast(dup ? '위시리스트에 이미 있어 독서완료에서만 뺐어요' : '위시리스트로 되돌렸어요');
  }

  /* ============================================================
     10. 이 기기 저장 (localStorage) — 서버에 올리지 않습니다
     ============================================================ */
  function saveBookLocal(book) {
    upsertLocal(book);
  }

  function loadBooks() {
    state.books = readCache();
    render();
    return Promise.resolve();
  }

  /* ============================================================
     11. 기기 상태 표시
     ============================================================ */
  function setStatus(kind) {
    var dot = $('statusDot'), txt = $('statusText');
    if (kind === 'online') { dot.className = 'dot on'; txt.textContent = '서버 조회 가능'; }
    else if (kind === 'offline') { dot.className = 'dot off'; txt.textContent = '서버 없이 이 기기에서만 저장 중'; }
    else if (kind === 'local') { dot.className = 'dot'; txt.textContent = '이 기기에만 저장 중'; }
    else { dot.className = 'dot'; txt.textContent = '준비 중…'; }
  }

  /* ============================================================
     12. 검색 (Google Books + Open Library)
     ============================================================ */
  function cleanCoverUrl(url) {
    return String(url).replace(/^http:/i, 'https:').replace(/&edge=curl/g, '').trim();
  }

  /* 책 소개 글을 화면에 넣기 좋게 다듬습니다 (태그·줄바꿈 정리 + 길이 제한) */
  function cleanSummary(text, max) {
    var s = String(text || '')
      .replace(/<[^>]*>/g, ' ')
      .replace(/&[a-z]+;/gi, ' ')
      .replace(/\s+/g, ' ')
      .trim();
    if (!s) return '';
    max = max || 300;
    if (s.length > max) {
      var cut = s.slice(0, max);
      var m = cut.match(/^[\s\S]*[.!?。？！]\s?/);
      s = (m && m[0].length > 80) ? m[0].trim() : cut.replace(/\s+\S*$/, '') + '…';
    }
    return s;
  }

  /* 구글북스에서 책 소개(줄거리)를 찾아 옵니다 — 없으면 빈 글 */
  function fetchBookSummary(title, author) {
    var t = String(title || '').trim();
    if (!t) return Promise.resolve('');
    var q = 'intitle:' + t + (author ? ' inauthor:' + String(author).split(',')[0].trim() : '');
    var url = GOOGLE_URL + '?q=' + encodeURIComponent(q) +
      '&maxResults=5&printType=books&langRestrict=ko';
    return fetchJSON(url).then(function (data) {
      var items = (data && data.items) || [];
      var i;
      for (i = 0; i < items.length; i++) {
        var s = cleanSummary((items[i].volumeInfo || {}).description);
        if (s) return s;
      }
      return '';
    }).catch(function () { return ''; });
  }

  function searchGoogle(q) {
    var url = GOOGLE_URL + '?q=' + encodeURIComponent(q) + '&maxResults=12&printType=books&orderBy=relevance';
    return fetchJSON(url).then(function (data) {
      var items = (data && data.items) || [];
      var out = [];
      for (var i = 0; i < items.length; i++) {
        var v = items[i].volumeInfo || {};
        var links = v.imageLinks || {};
        var cover = links.thumbnail || links.smallThumbnail || '';
        if (!v.title) continue;
        out.push({
          title: v.subtitle ? v.title + ' : ' + v.subtitle : v.title,
          author: (v.authors || []).join(', '),
          cover: cover ? cleanCoverUrl(cover) : '',
          year: String(v.publishedDate || '').slice(0, 4),
          summary: cleanSummary(v.description),
          source: 'Google Books'
        });
      }
      return out;
    });
  }

  function searchOpenLibrary(q) {
    var url = OPENLIB_URL + '?q=' + encodeURIComponent(q) + '&limit=12' +
      '&fields=key,title,subtitle,author_name,cover_i,first_publish_year';
    return fetchJSON(url).then(function (data) {
      var docs = (data && data.docs) || [];
      var out = [];
      for (var i = 0; i < docs.length; i++) {
        var d = docs[i];
        if (!d.title) continue;
        out.push({
          title: d.subtitle ? d.title + ' : ' + d.subtitle : d.title,
          author: (d.author_name || []).slice(0, 3).join(', '),
          cover: d.cover_i ? ('https://covers.openlibrary.org/b/id/' + d.cover_i + '-L.jpg') : '',
          year: d.first_publish_year ? String(d.first_publish_year) : '',
          source: 'Open Library'
        });
      }
      return out;
    });
  }

  function normKey(s) {
    return String(s || '').toLowerCase().replace(/[\s:·,.\-()\[\]]/g, '');
  }

  function dedupe(list) {
    var seen = {}, out = [];
    for (var i = 0; i < list.length; i++) {
      var b = list[i];
      var key = normKey(b.title) + '|' + normKey(b.author);
      if (seen[key] === undefined) { seen[key] = out.length; out.push(b); }
      else {
        var prev = out[seen[key]];
        if (!prev.cover && b.cover) prev.cover = b.cover;
        if (!prev.year && b.year) prev.year = b.year;
        if (!prev.summary && b.summary) prev.summary = b.summary;
      }
    }
    return out;
  }

  function setSearchState(text, warn) {
    var s = $('searchState');
    s.hidden = false;
    s.innerHTML = text;
    s.className = 'search-state' + (warn ? ' warn' : '');
  }

  function wait(ms) {
    return new Promise(function (resolve) { setTimeout(resolve, ms); });
  }

  /* 서버(알라딘)에서 표지까지 찾아 오는 검색.
     브라우저의 CORS·할당량 문제를 피하려고 Supabase 함수가 대신 받아 옵니다.
     (비밀번호 없는 공용 함수 nw_search_books_start / result) */
  function searchServer(q) {
    if (!isRemote()) return Promise.resolve([]);

    return rpc('nw_search_books_start', { p_q: q }).then(function (start) {
      if (!start) return [];
      if (start.done) return tagServer(start.items);

      var id = start.request_id;
      if (!id) return [];
      var tries = 0;

      function poll() {
        tries += 1;
        if (tries > 16) return [];
        return rpc('nw_search_books_result', { p_request_id: id, p_q: q }).then(function (res) {
          if (res && res.done) return tagServer(res.items);
          return wait(350).then(poll);
        });
      }

      return wait(500).then(poll);
    });
  }

  function tagServer(items) {
    var list = Array.isArray(items) ? items : [];
    return list.filter(function (b) { return b && b.title; }).map(function (b) {
      return {
        title: String(b.title || ''),
        author: String(b.author || ''),
        cover: String(b.cover || '').replace('/cover200/', '/cover500/').replace(/^http:/i, 'https:'),
        year: String(b.year || ''),
        summary: cleanSummary(b.summary || b.description),
        source: '알라딘'
      };
    });
  }

  function directSearch(q) {
    var failed = { google: false, openlib: false };
    var g = searchGoogle(q).catch(function () { failed.google = true; return []; });
    var o = searchOpenLibrary(q).catch(function () { failed.openlib = true; return []; });
    return Promise.all([g, o]).then(function (groups) {
      return { list: dedupe(groups[0].concat(groups[1])), failed: failed };
    });
  }

  function rankResults(list, q) {
    var key = normKey(q);
    function score(b) {
      var t = normKey(b.title);
      var s = 0;
      if (t === key) s += 100;
      else if (t.indexOf(key) === 0) s += 60;
      else if (t.indexOf(key) > 0) s += 20;
      if (/\[세트\]|세트|큰글자|필사집|북투어|한정판|굿즈|사은품|볼펜|북마크/.test(b.title)) s -= 200;
      return s;
    }
    return list.map(function (b, i) { return { b: b, i: i, s: score(b) }; })
      .sort(function (a, b) {
        return (b.s - a.s) ||
          (a.b.title.length - b.b.title.length) ||
          (a.i - b.i);
      })
      .map(function (x) { return x.b; });
  }

  function runSearch(q) {
    q = String(q || '').trim();
    if (!q) { $('bookQuery').focus(); return; }

    $('searchBtn').disabled = true;
    $('results').innerHTML = '';
    setSearchState('책과 표지를 찾고 있어요…', false);

    var serverError = '';
    searchServer(q).catch(function (err) {
      serverError = (err && err.message) ? String(err.message) : 'error';
      return [];
    }).then(function (list) {
      if (list.length) {
        var shown = rankResults(list, q).slice(0, 12);
        setSearchState(shown.length + '권을 찾았어요. 책을 고르면 오늘 날짜로 꽂힙니다.');
        renderResults(shown);
        $('searchBtn').disabled = false;
        return;
      }

      // 서버 검색이 비었으면 브라우저에서 직접 한 번 더
      return directSearch(q).then(function (res) {
        $('searchBtn').disabled = false;
        if (!res.list.length) {
          var missing = serverError && (serverError.indexOf('PGRST202') >= 0 || serverError.indexOf('404') >= 0);
          if (missing) {
            setSearchState('표지 검색 서버를 준비 중이에요. 아래 <b>직접 추가하기</b>로 제목을 넣어 담아 주세요.', true);
            return;
          }
          var why = serverError ? ' (검색 서버 응답이 없어요)' : '';
          setSearchState(
            (res.failed.google && res.failed.openlib)
              ? '책을 찾지 못했어요' + why + '. 아래에서 직접 추가할 수 있어요.'
              : '검색 결과가 없어요' + why + '. 다른 제목으로 찾아보거나 아래에서 직접 추가해 주세요.',
            true);
          return;
        }
        var note = '';
        if (res.failed.google) note = ' (Google Books 응답 없음 · Open Library 결과)';
        else if (res.failed.openlib) note = ' (Open Library 응답 없음 · Google Books 결과)';
        setSearchState(res.list.length + '권을 찾았어요. 책을 고르면 오늘 날짜로 꽂힙니다.' + note, false);
        renderResults(res.list);
      });
    }).catch(function () {
      $('searchBtn').disabled = false;
      setSearchState('검색에 실패했어요. 잠시 뒤 다시 해보거나 아래에서 직접 추가해 주세요.', true);
    });
  }

  function renderResults(list) {
    var box = $('results');
    box.innerHTML = '';
    for (var i = 0; i < list.length; i++) box.appendChild(resultCard(list[i]));
  }

  function resultCard(b) {
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'result';

    var cover = document.createElement('span');
    cover.className = 'book-cover';
    paintCover(cover, b);

    var t = document.createElement('div');
    t.className = 'result-title';
    t.textContent = b.title;

    var sub = document.createElement('div');
    sub.className = 'result-sub';
    sub.textContent = [b.author, b.year].filter(Boolean).join(' · ') || b.source || '';

    btn.appendChild(cover);
    btn.appendChild(t);
    btn.appendChild(sub);

    btn.addEventListener('click', function () {
      closeSheet('add');
      openBook('new', {
        title: b.title,
        author: b.author,
        cover: b.cover || '',
        date: todayYmd(),
        rating: null,
        review: '',
        summary: b.summary || ''
      });
      if (!b.cover) toast('표지가 없어 기본 표지로 시작할게요. 표지 바꾸기에서 사진을 넣을 수 있어요.');
      /* 알라딘 결과에는 소개 글이 없으니, 구글북스에서 줄거리를 한 번 더 찾아 봅니다 */
      if (!b.summary) {
        fetchBookSummary(b.title, b.author).then(function (sum) {
          if (!sum || !$('bookSheet') || $('bookSheet').hidden) return;
          if ($('dTitle').value.trim() !== b.title) return;   // 다른 책으로 바뀌었으면 그만
          if ($('dSummary').value.trim()) return;             // 이미 적은 글이 있으면 그만
          $('dSummary').value = sum;
        });
      }
    });
    return btn;
  }

  /* ============================================================
     13. 별점
     ============================================================ */
  function buildStars() {
    var box = $('dStars');
    box.innerHTML = '';
    for (var i = 1; i <= 5; i++) {
      var star = document.createElement('span');
      star.className = 'star';
      var bg = document.createElement('span');
      bg.className = 'star-bg';
      bg.textContent = '★';
      var fg = document.createElement('span');
      fg.className = 'star-fg';
      fg.textContent = '★';
      var left = document.createElement('button');
      left.type = 'button';
      left.className = 'half left';
      left.setAttribute('aria-label', (i - 0.5) + '점');
      var right = document.createElement('button');
      right.type = 'button';
      right.className = 'half right';
      right.setAttribute('aria-label', i + '점');
      star.appendChild(bg); star.appendChild(fg); star.appendChild(left); star.appendChild(right);
      box.appendChild(star);
    }

    box.addEventListener('click', function (e) {
      var t = e.target;
      if (!t || !t.classList) return;
      if (t.classList.contains('half')) {
        var v = Number(t.getAttribute('aria-label').replace('점', ''));
        state.rating = (state.rating === v) ? null : v;
        paintStars();
      }
    });
  }

  function paintStars() {
    var stars = $('dStars').children;
    var v = state.rating;
    for (var i = 0; i < stars.length; i++) {
      var fill = 0;
      if (v !== null && v !== undefined) fill = Math.max(0, Math.min(1, v - i));
      var fg = stars[i].querySelector('.star-fg');
      fg.style.width = (fill * 100) + '%';
    }
    var txt = '—';
    if (v !== null && v !== undefined) txt = (v % 1 === 0 ? String(v) : v.toFixed(1)) + '점';
    $('dRateValue').textContent = txt;
    $('dRateClear').hidden = (v === null || v === undefined);
  }

  /* ============================================================
     14. 이벤트 연결
     ============================================================ */
  function bind() {
    // 상단: 추천 목록 다시 불러오기
    $('seedResetBtn').addEventListener('click', function () {
      resetSeed();
    });

    $('addBtn').addEventListener('click', function () {
      if (state.tab === 'wish') { openCapture(); return; }
      $('bookQuery').value = '';
      $('results').innerHTML = '';
      $('searchState').hidden = true;
      openSheet('add');
      setTimeout(function () { try { $('bookQuery').focus(); } catch (e) {} }, 120);
    });

    // 위시리스트 / 독서완료 탭
    var tabBtns = $('tabs').querySelectorAll('.tab');
    for (var t = 0; t < tabBtns.length; t++) {
      tabBtns[t].addEventListener('click', function (e) {
        switchTab(e.currentTarget.getAttribute('data-tab'));
      });
    }

    // 위시리스트 정렬
    var wchips = $('sortsWish').querySelectorAll('.chip');
    for (var w = 0; w < wchips.length; w++) {
      wchips[w].addEventListener('click', function (e) {
        var sort = e.currentTarget.getAttribute('data-wsort');
        state.wishSort = sort;
        try { localStorage.setItem(KEYS.wishSort, sort); } catch (err) {}
        for (var k = 0; k < wchips.length; k++) wchips[k].classList.toggle('is-on', wchips[k] === e.currentTarget);
        render();
      });
      wchips[w].classList.toggle('is-on', wchips[w].getAttribute('data-wsort') === state.wishSort);
    }

    // 위시리스트 전체 선택 / 선택 해제
    if ($('wishSelAll')) $('wishSelAll').addEventListener('click', toggleWishSelAll);
    // 선택한 책 한 번에 지우기
    if ($('wishSelDel')) $('wishSelDel').addEventListener('click', deleteSelectedWish);

    // 도서관 찾기 / 즐겨찾기
    $('libPickBtn').addEventListener('click', function () {
      state.pickQuery = '';
      $('libQuery').value = '';
      openSheet('picker');
      renderLibPicker();
    });
    $('libQuery').addEventListener('input', function () {
      state.pickQuery = $('libQuery').value;
      renderLibPicker();
    });

    // 위시리스트 담기 (캡처 / 직접 입력)
    $('capFile').addEventListener('change', function (e) {
      var picked = [];
      var fl = e.target.files || [];
      for (var fi = 0; fi < fl.length; fi++) picked.push(fl[fi]);
      e.target.value = '';
      handleCaptureFiles(picked);
    });
    $('capSearchBtn').addEventListener('click', searchCoversForLines);
    $('manAdd').addEventListener('click', addManualWish);
    if ($('manSearchAdd')) $('manSearchAdd').addEventListener('click', searchCoversForManual);
    $('manTitle').addEventListener('keydown', function (e) {
      if (e.key === 'Enter') { e.preventDefault(); searchCoversForManual(); }
    });

    // 위시리스트 책 시트
    $('wRead').addEventListener('click', function () {
      if (state.wishOpenId) markRead(state.wishOpenId);
    });
    $('wDelete').addEventListener('click', function () {
      if (!state.wishOpenId) return;
      if (!state.wishDeleteArmed) {
        state.wishDeleteArmed = true;
        $('wDelete').classList.add('armed');
        $('wDelete').textContent = '정말 뺄까요?';
        return;
      }
      var id = state.wishOpenId;
      state.wishDeleteArmed = false;
      removeWish(id);
      closeSheet('wish');
      toast('위시리스트에서 뺐어요');
    });

    // 책장 검색
    var searchTimer = null;
    $('searchInput').addEventListener('input', function () {
      state.query = $('searchInput').value;
      $('searchClear').hidden = !state.query;
      if (searchTimer) clearTimeout(searchTimer);
      searchTimer = setTimeout(render, 140);
    });
    $('searchClear').addEventListener('click', function () {
      $('searchInput').value = '';
      state.query = '';
      $('searchClear').hidden = true;
      render();
    });

    // 정렬
    var chips = $('sorts').querySelectorAll('.chip');
    for (var i = 0; i < chips.length; i++) {
      chips[i].addEventListener('click', function (e) {
        var sort = e.currentTarget.getAttribute('data-sort');
        state.sort = sort;
        try { localStorage.setItem(KEYS.sort, sort); } catch (err) {}
        for (var k = 0; k < chips.length; k++) chips[k].classList.toggle('is-on', chips[k] === e.currentTarget);
        render();
      });
      chips[i].classList.toggle('is-on', chips[i].getAttribute('data-sort') === state.sort);
    }

    // 책 추가 시트
    $('searchForm').addEventListener('submit', function (e) {
      e.preventDefault();
      runSearch($('bookQuery').value);
    });
    $('manualToggle').addEventListener('click', function () {
      closeSheet('add');
      openBook('new', { title: '', author: '', cover: '', date: todayYmd(), rating: null, review: '' });
      $('coverTools').hidden = false;
      setTimeout(function () { try { $('dTitle').focus(); } catch (err) {} }, 150);
    });

    // 시트 닫기
    var closers = document.querySelectorAll('[data-close]');
    for (var c = 0; c < closers.length; c++) {
      closers[c].addEventListener('click', function (e) {
        closeSheet(e.currentTarget.getAttribute('data-close'));
      });
    }
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') closeAllSheets();
    });

    // 상세 시트
    $('dTitle').addEventListener('input', function () {
      if (!state.tmpCover) paintDetailCover();
    });
    $('dAuthor').addEventListener('input', function () {
      if (!state.tmpCover) paintDetailCover();
    });
    $('dReview').addEventListener('input', updateReviewCount);
    $('dSummary').addEventListener('input', updateSummaryCount);
    $('dSave').addEventListener('click', saveBook);
    $('dDelete').addEventListener('click', deleteBook);
    $('dToWish').addEventListener('click', moveBookToWishlist);
    $('dRateClear').addEventListener('click', function () { state.rating = null; paintStars(); });

    $('dCoverToggle').addEventListener('click', function () {
      $('coverTools').hidden = !$('coverTools').hidden;
    });
    $('dCoverUrlApply').addEventListener('click', function () {
      var url = $('dCoverUrl').value.trim();
      if (!/^https?:\/\//i.test(url)) { toast('http:// 또는 https:// 로 시작하는 주소를 넣어 주세요'); return; }
      state.tmpCover = url;
      paintDetailCover();
      toast('표지 주소를 넣었어요');
    });
    $('dCoverGen').addEventListener('click', function () {
      var title = $('dTitle').value.trim();
      if (!title) { toast('제목을 먼저 넣어 주세요'); $('dTitle').focus(); return; }
      state.tmpCover = makeDefaultCover(title, $('dAuthor').value.trim());
      paintDetailCover();
      toast('기본 표지를 만들었어요');
    });
    $('dCoverRemove').addEventListener('click', function () {
      state.tmpCover = '';
      paintDetailCover();
    });
    $('dCoverFile').addEventListener('change', function (e) {
      var file = e.target.files && e.target.files[0];
      if (!file) return;
      fileToCover(file).then(function (dataUrl) {
        state.tmpCover = dataUrl;
        paintDetailCover();
        toast('사진을 표지로 넣었어요');
      }).catch(function () {
        toast('사진을 읽지 못했어요. 다른 사진으로 해보세요.');
      });
      e.target.value = '';
    });

    // 화면 크기 바뀌면 책장 다시 배치
    var resizeTimer = null;
    window.addEventListener('resize', function () {
      if (resizeTimer) clearTimeout(resizeTimer);
      resizeTimer = setTimeout(render, 200);
    });

  }

  /* ============================================================
     15. 시작
     ============================================================ */
  function boot() {
    state.favs = readFavs();
    buildStars();
    bind();
    state.books = readCache();
    loadWish();
    setStatus(isRemote() ? 'local' : 'offline');
    askServerLibraries();   // 서버가 실시간 조회를 지원하는 도서관 목록 확인
    window.__fbReady = true;
  }

  /* 추천 도서 목록 다시 불러오기 (내가 담은 책은 그대로 두고 빠진 추천 책만 보충) */
  function resetSeed() {
    var seed = window.LB_SEED || [];
    if (!Array.isArray(seed) || !seed.length) { toast('내장 추천 목록이 없어요'); return; }
    var have = {};
    state.wish.forEach(function (w) { have[normKey(w.title)] = 1; });
    state.books.forEach(function (b) { have[normKey(b.title)] = 1; });
    var added = 0;
    var list = [];
    seed.forEach(function (b) {
      if (have[normKey(b.title)]) return;
      added += 1;
      list.push({
        id: String(b.id || uuid()),
        title: String(b.title || ''),
        author: String(b.author || ''),
        cover: String(b.cover || ''),
        memo: String(b.memo || ''),
        source: '추천도서',
        created_at: String(b.created_at || new Date().toISOString())
      });
    });
    if (!added) { toast('추천 도서 ' + seed.length + '권이 이미 모두 담겨 있어요'); return; }
    state.wish = list.concat(state.wish);
    cacheWish();
    try { localStorage.setItem(KEYS.seeded, '1'); } catch (e) {}
    switchTab('wish');
    render();
    toast('추천 도서 ' + added + '권을 다시 담았어요');
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();

  // 서비스 워커 (홈 화면 앱으로 쓸 때) — 새 버전이 준비되면 한 번 새로고침
  if ('serviceWorker' in navigator) {
    var hadController = !!navigator.serviceWorker.controller;
    var reloading = false;
    navigator.serviceWorker.addEventListener('controllerchange', function () {
      if (!hadController || reloading) return;
      reloading = true;
      location.reload();
    });
    window.addEventListener('load', function () {
      navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' })
        .then(function (reg) { reg.update().catch(function () {}); })
        .catch(function () {});
    });
  }
})();
