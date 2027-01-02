// 날짜는 한국 시간 기준이다. 같은 이벤트를 참조하는 화면은 아래 값을 공유한다.
const releaseSchedule = (() => {
  const start = '2026-12-19';
  const demo = '2026-12-21';
  const beta = '2027-02-22';
  const integrated = '2027-05-03';
  const ios = '2027-07-19';
  const androidBeta = '2027-09-13';
  const android = '2027-10-11';
  const sprintDates = [
    [start,demo], [start,demo], [start,demo],
    [start,demo], [demo,demo], [demo,'2027-02-07'],
    ['2027-02-08','2027-02-21'], [beta,'2027-02-28'], ['2027-03-01','2027-03-14'],
    ['2027-03-15','2027-03-21']
  ];
  const resultDates = [
    ['2027-01-02','2027-01-10'], ['2027-01-11','2027-01-24'], ['2027-01-25',sprintDates[5][1]]
  ];
  const stages = [
    ['2027-03-22','2027-04-04'], ['2027-04-05','2027-04-18'], ['2027-04-19','2027-05-02'],
    [integrated,'2027-05-30'], ['2027-05-31','2027-06-06'], ['2027-06-07','2027-07-04'],
    ['2027-07-05','2027-07-18'], [ios,'2027-09-12'], [androidBeta,'2027-10-10']
  ];
  const limited = '2027-07-12';
  const androidSubmission = '2027-10-04';
  const short = date => date.slice(5).replace('-', '/');
  const range = ([a,b]) => short(a) + '–' + short(b);
  const sprintLabels = sprintDates.map(range);
  const checks = [
    [sprintLabels[0],'iOS','iPhone 12 Pro Max 앱 설치·실행 및 저장 공간 확인'],
    ['구현 90% 이후','iOS','실기기 비행기 모드에서 촬영한 10장의 수량·방향·내용 대조'],
    [sprintLabels[5],'iOS','초점·줌과 기기별 지원값 대조'],
    [sprintLabels[5],'iOS','노출 고정·자동 복귀 및 실제 적용값 확인'],
    [sprintLabels[5],'iOS','코칭 전후 비교 및 삭제 후 재실행'],
    [sprintLabels[5],'iOS','100회 중 99회 이상 저장, 유실 0건, p95 2초 이내'],
    [sprintLabels[7],'운영','초보자 5명 중 4명 이상이 도움 없이 첫 세 장에서 간직할 한 장 선택'],
    [sprintLabels[6],'서버','서버 중단 시 촬영 가능, 사진·위치·경로 전송 0건'],
    [sprintLabels[6],'운영','유료 팀 등록, TestFlight 제출 권한·심사 승인 확인'],
    [sprintLabels[7],'운영','TestFlight 첫 초대 및 설치 확인']
  ];
  // 기존 브라우저의 검수 키를 유지한다. 6과 9는 배포 후 운영 항목이다.
  const releaseChecks = checks.map(([date, team, title], id) => ({date, team, title, id}))
    .filter(item => item.id !== 6 && item.id !== 9);
  return {resultDates, releaseChecks, start, demo, beta, integrated, ios, android, sprintDates, sprintLabels, checks,
          stages, limited, androidSubmission, androidBeta, range, short};
})();
