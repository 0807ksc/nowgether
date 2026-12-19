"""Hand-authored scenes. Only labels and source IDs refer to the research notes."""
import json
from pathlib import Path

# short, explanatory, reference IDs, six training scenes, development and two test scenes
BANK = {
    "protect_highlights": (
        "밝기를 {value} EV로 낮춰 보세요.",
        "밝은 곳의 결이 보이도록 밝기를 {value} EV로 낮춰 보세요.",
        ["JA01", "FR24"],
        "구름이 하얗게 날아감|눈밭이 지나치게 밝음|조명이 번진 공연장|노을 색이 옅게 찍힘|흰 벽에 무늬가 안 보임|유리창이 눈부심|아침 햇살이 센 부두|폭포 물보라가 새하얌|실루엣 뒤로 밝게 뜬 하늘"),
    "lift_subject": (
        "밝기를 {value} EV로 올려 보세요.",
        "피사체가 더 잘 보이도록 밝기를 {value} EV로 올려 보세요.",
        ["EN02", "JA01"],
        "역광에서 어두운 얼굴|그늘 속 인물|창가에 앉은 친구|햇빛을 등진 가족|검게 나온 강아지|빛이 뒤에서 드는 카페|어둡게 찍힌 조각상|석양 앞의 졸업생|창을 등진 연주자의 표정"),
    "freeze_motion": (
        "셔터를 {value}초로 맞춰 보세요.",
        "움직임을 또렷하게 담으려면 셔터를 {value}초로 맞춰 보세요.",
        ["KO03", "JA04"],
        "뛰어가는 아이|솟아오르는 물방울|점프하는 선수|날아가는 새|달리는 강아지|회전하는 무용수|손을 흔드는 친구|튕겨 오르는 테니스공|바람에 흩날리는 꽃잎을 또렷하게"),
    "show_motion": (
        "잔상이 남도록 셔터를 {value}초로 맞춰 보세요.",
        "움직임의 궤적이 남도록 셔터를 {value}초로 맞춰 보세요.",
        ["KO11", "JA21", "JA22", "ES21"],
        "부드러운 물결 표현|불빛의 흐름 담기|지나가는 기차의 잔상|흐르는 계곡물|분수 줄기를 길게|사람들의 발걸음을 흐리게|자전거 불빛의 자취|회전목마의 빛이 길게 이어지게|비 오는 골목의 빗줄기"),
    "steady_camera": (
        "휴대폰을 단단한 곳에 받쳐 보세요.",
        "흔들림을 줄이려면 휴대폰을 단단한 곳에 받쳐 보세요.",
        ["JA04", "ES11"],
        "어두운 야경에서 손떨림|긴 노출로 찍는 야시장|실내 정물이 흔들림|야간에 간판이 흔들림|낮은 조도의 전시실|별빛을 길게 담는 중|새벽 거리에서 느린 셔터|밤하늘 촬영 중 손떨림|양초만 켠 방 안에서 흔들림"),
    "open_aperture": (
        "조리개를 ƒ{value}까지 열어 보세요.",
        "배경을 흐리게 하려면 조리개를 ƒ{value}까지 열어 보세요.",
        ["KO03", "JA02"],
        "꽃 뒤의 벽이 복잡함|인물 뒤의 차를 흐리게|뒤쪽 가로등을 부드럽게|배경과 컵 분리|책에 시선 모으기|렌즈로 얕은 심도 표현|복잡한 시장에서 과일 강조|여행지의 군중을 흐리게|뒤쪽 잔가지를 흐리게 담고 싶은 새 사진"),
    "blur_background": (
        "심도 효과를 ƒ{value}로 맞춰 보세요.",
        "배경이 흐려지도록 심도 효과를 ƒ{value}로 맞춰 보세요.",
        ["KO03"],
        "인물 모드로 고양이 강조|꽃다발 뒤를 부드럽게|배경 간판을 흐리게|카페에서 인물 모드|뒤쪽 의자가 시선을 끔|초상 사진 배경 정리|소프트웨어로 배경 흐림 조절|피사체 뒤 책장 무늬가 선명한 인물 모드|심도 효과로 눈사람 강조"),
    "level_horizon": (
        "수평선을 격자에 맞춰 보세요.",
        "수평선이 격자와 나란해지도록 휴대폰을 기울여 보세요.",
        ["KO04", "KO05"],
        "기울어진 바닷가|비스듬히 찍힌 호수|수평이 어긋난 강가|해변 사진의 경사|기울어진 일출|비스듬한 수평선|물과 하늘의 경계가 기울어짐|가로로 비뚤어진 저수지|섬 뒤 수평선이 비스듬함"),
    "frame_thirds": (
        "피사체를 {direction} 격자 교차점에 맞춰 보세요.",
        "선택한 피사체를 {direction} 격자 교차점에 맞춰 보세요.",
        ["KO04", "KO05"],
        "등대 옆에 여백 남기기|중앙의 나무를 옮겨 담기|꽃의 위치 조정|강변의 인물과 여백|멀리 보이는 작은 배|격자 위에 건물 배치|혼자 서 있는 사람|들판의 풍차 옆으로 시선이 흐르게|먼 산과 정자 사이 여백"),
    "abstain": (
        "SKIP", "SKIP", [],
        "정보 부족|조정 불가|신뢰도 낮음|의도 미확인|설정 한계|변경 필요 없음|대상 불명확|촬영 모드가 지원하지 않음|근거가 서로 충돌함"),
}

SYSTEM = ("사진 코칭. 승인된 동작만 한국어 한 문장으로 안내하세요. "
          "수치는 {value}, 위치는 {direction}으로 쓰고 abstain이면 SKIP만 출력하세요.")


def prompt(action, style, scene):
    if action not in BANK or style not in ("간단", "이유 포함"):
        raise ValueError("지원하지 않는 동작 또는 문체")
    return [{"role": "system", "content": SYSTEM},
            {"role": "user", "content": f"장면={scene}\n동작={action}\n문체={style}"}]


def checked(action, style, candidate):
    """Only deliver pre-approved phrases. Rendering stays in the camera engine."""
    if (not isinstance(action, str) or action not in BANK or action == "abstain"
            or style not in ("간단", "이유 포함") or not isinstance(candidate, str)):
        return None
    approved = BANK[action][style == "이유 포함"]
    return approved if candidate == approved else None


def build():
    groups = {"train": [], "valid": [], "test": []}
    for i, (action, (short, full, refs, scenes)) in enumerate(BANK.items()):
        assert len(scenes.split("|")) == 9
        for j, scene in enumerate(scenes.split("|")):
            group = "train" if j < 6 else "valid" if j == 6 else "test"
            detailed = (i + j) % 2
            style = ("간단", "이유 포함")[detailed]
            answer = (short, full)[detailed]
            assert action == "abstain" or checked(action, style, answer) == answer
            groups[group].append(dict(action=action, style=style, scene=scene, refs=refs,
                                      answer=answer))
    assert len({x["scene"] for data in groups.values() for x in data}) == 90
    return groups


if __name__ == "__main__":
    directory = Path("data")
    directory.mkdir(exist_ok=True)
    for group, rows in build().items():
        with (directory / (group + ".jsonl")).open("w", encoding="utf-8") as out:
            for row in rows:
                print(json.dumps(row, ensure_ascii=False), file=out)
