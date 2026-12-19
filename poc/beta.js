function saveBetaShot(crop) {
  const canvas = document.createElement('canvas');
  canvas.width = 720;
  canvas.height = Math.round(canvas.width / crop.aspect);
  drawPhoto(canvas, source, stream ? null : samplePics[camera], crop, false, front && !!stream);
  try {
    const photos = readBetaPhotos();
    photos.unshift({ image: canvas.toDataURL('image/jpeg', .8), label: shotLabel(crop) });
    localStorage.setItem('nowgether.beta.photos', JSON.stringify(photos));
    cam.close();
  } catch {
    message('저장 공간을 확인하거나 이전 사진을 삭제해 주세요.');
  }
}

function readBetaPhotos() {
  return JSON.parse(localStorage.getItem('nowgether.beta.photos') || '[]');
}

if (scene === 'beta') {
  document.title = '나우게더 · 첫 베타';
  const css = document.createElement('link');
  css.rel = 'stylesheet';
  css.href = 'beta.css';
  document.head.append(css);
  const beta = document.createElement('section');
  beta.id = 'beta';
  document.querySelector('.layout').replaceWith(beta);
  beta.innerHTML = `
    <div class="brand">nowgether <span>iPhone 비공개 베타 · 목표 화면</span></div>
    <div class="intro">
      <div><small>2027. 02. 08　/　TestFlight</small>
        <h1>같은 한 잔,<br>다르게 찍어보기</h1>
        <p>커피를 한 장 찍고, 코칭을 보며 밝기를 바꿔 보세요.<br>최근 두 장을 나란히 비교할 수 있어요.</p>
        <button id="shoot">카메라 열기　↗</button>
        <p id="privacy">예시 사진으로 시작해요. 기기 카메라는 선택 사항이며<br>사진은 이 브라우저에만 저장돼요.</p>
      </div>
      <img src="assets/cafe.png" alt="촬영 연습용 카페 장면">
    </div>
    <h2 id="albumTitle"></h2><div id="album"></div>
    <h2>1차 오픈 준비 <span id="count"></span></h2>
    <p>12월 19일 기준 Swift 앱은 시작 화면까지 구현됐어요. 아래는 이 브라우저에서 직접 관리하는 검수 기록입니다.</p>
    <div id="tasks"></div><p id="feedback" role="status"></p>`;
  const tasks = [
    ['12.21–27','iOS','두 기기 확보 및 서명한 앱 실행'],
    ['12.28–01.03','iOS','비행기 모드에서 10장 촬영 후 재실행해 열기'],
    ['01.04–10','iOS','초점·줌과 기기별 지원값 대조'],
    ['01.11–17','iOS','노출 고정·자동 복귀 및 실제 적용값 확인'],
    ['01.18–24','iOS','코칭 전후 비교 및 삭제 후 재실행'],
    ['01.25–31','iOS','100회 중 99회 이상 저장, 유실 0건, p95 2초 이내'],
    ['01.25–31','운영','5명 중 4명이 도움 없이 2분 안에 비교 완료'],
    ['02.01–07','서버','서버 중단 시 촬영 가능, 사진·위치·경로 전송 0건'],
    ['02.01–07','운영','권한 복구·결함 재검수, 심사 승인 및 초대 준비'],
    ['02.08','운영','TestFlight 첫 초대 및 설치 확인']
  ];
  const status = beta.querySelector('#feedback');
  const count = beta.querySelector('#count');
  function updateCount() {
    count.textContent = beta.querySelectorAll('input:checked').length + ' / ' + tasks.length;
  }
  tasks.forEach(([date, team, title], i) => {
    const label = document.createElement('label');
    label.innerHTML = `<input type="checkbox"><small>${date} · ${team}</small><span>${title}</span>`;
    const box = label.querySelector('input');
    const key = 'nowgether.beta.task.' + i;
    try { box.checked = localStorage.getItem(key) === '1'; } catch { status.textContent = '기록 저장이 제한되어 있어요.'; }
    box.onchange = () => {
      try { localStorage.setItem(key, box.checked ? '1' : '0'); }
      catch { status.textContent = '현재 체크 상태는 새로고침하면 사라져요.'; }
      updateCount();
    };
    beta.querySelector('#tasks').append(label);
  });
  updateCount();
  function showAlbum() {
    const album = beta.querySelector('#album');
    album.replaceChildren();
    let photos;
    try { photos = readBetaPhotos(); }
    catch { status.textContent = '브라우저 저장소에 접근할 수 없어요.'; return; }
    beta.querySelector('#albumTitle').textContent = photos.length ? '최근 사진 · ' + photos.length + '장' : '첫 사진을 찍으면 여기에 표시돼요';
    photos.slice(0, 2).reverse().forEach((photo, i, pair) => {
      const item = document.createElement('div');
      item.innerHTML = '<img><p></p><button>삭제</button>';
      const img = item.querySelector('img');
      img.src = photo.image;
      img.alt = i === pair.length - 1 ? '최근 촬영' : '이전 촬영';
      item.querySelector('p').textContent = photo.label;
      item.querySelector('button').onclick = () => {
        if (!confirm('이 사진을 삭제할까요?')) return;
        const current = readBetaPhotos();
        if (JSON.stringify(current) !== JSON.stringify(photos)) return showAlbum();
        current.splice(pair.length - 1 - i, 1);
        localStorage.setItem('nowgether.beta.photos', JSON.stringify(current));
        showAlbum();
      };
      album.append(item);
    });
  }
  beta.querySelector('#shoot').onclick = () => openCamera('ev');
  cam.addEventListener('close', showAlbum);
  showAlbum();
}
