# 이글루 마을

SKT ALEPH 수강생이 이글루 하나씩을 맡아 자기 프로젝트를 공유하는 3D 마을입니다. Three.js r160 기반 정적 사이트이고, DB와 로그인은 Supabase, 배포는 Vercel을 씁니다.

- 공개 주소: https://igloo-village.vercel.app/
- `main`에 합쳐지면 Vercel이 자동으로 배포합니다.

## 지금 되는 것

- 로그인, 초대 코드 가입, 이글루 선택(깃발 저장)
- 다른 사람의 깃발 실시간 표시
- 자기 이글루 안에서 이름 바꾸기
- 회전과 확대가 되는 임시 3D 이글루 내부
- 개발팀 전용 관측소의 성장 실험 대시보드: 기존 5명 고정 비교, 사용자별 그래프 토글, 전체 방문 추이

자기 이글루의 상자에 프로젝트 링크를 올릴 수 있습니다. 공개/비공개와 우편 발송은 아직 화면에 연결되지 않아, 올린 프로젝트는 지금 주인에게만 보입니다. 구현 상태와 다음 작업은 [PROGRESS.md](PROGRESS.md)를 봅니다.

## 함께 작업하기

작업 규칙은 [CONTRIBUTING.md](CONTRIBUTING.md)를 먼저 읽어 주세요.

## 로컬 실행

프로젝트 폴더에서 다음 명령을 실행하고 http://localhost:8123 을 엽니다. 빌드 과정은 없습니다.

```sh
python -m http.server 8123
```

- Three.js와 Supabase SDK는 jsDelivr CDN에서 불러오므로 인터넷 연결이 필요합니다.
- **로컬에서도 실제 Supabase DB에 연결됩니다.** 시험으로 만든 계정과 메시지는 실제 사이트에 그대로 나타납니다.
- 파일을 고쳤는데 그대로 보이면 `Ctrl+Shift+R`로 새로고침합니다.

## 테스트

```sh
node --test tests/*.test.mjs
```

DB 권한 검증은 [backend/verify/verify-access.sql](backend/verify/verify-access.sql)에 있으며, 변경 내용을 모두 롤백합니다.

## 폴더 구성

| 위치 | 내용 |
| --- | --- |
| `index.html`, `styles.css` | 첫 화면과 공통 스타일. `index.html`이 `src/main.js`를 불러옵니다 |
| `src/main.js` | 마을 장면, 입력, 카메라, 이글루 상태, 하단 UI, 장면 전환 |
| `src/village/` | 지형, 도로·호수·나무·가로등 등 마을 소품, 우편함, 통계 건물 |
| `src/board/` | 광장 익명 게시판과 그 3D 게시판 물체 |
| `src/room/` | 이글루 내부 3D 방, 프로젝트 카드·테마, 피드백·리액션, 바깥 불빛 |
| `src/lighthouse/` | 등대 내부 서재, 자료보관함, 업로드 현황 대시보드, 전체 메일 |
| `src/observatory/` | 개발팀 전용 관측소(방문 통계와 성장 실험 분석) |
| `src/ui/` | 로그인·가입, 비밀번호 초기화 요청, 튜토리얼, 우편함 알림, 품질 조절 |
| `backend/` | Supabase 연결 코드, `schema.sql`, `migrations/`(적용한 DB 변경), `verify/`(롤백 검증) |
| `api/` | Vercel 서버 함수(개선 의견 AI 정리) |
| `tests/` | `node --test tests/*.test.mjs`로 돌리는 시험 |
| `assets/`, `blender/` | 3D 모델·텍스처와 그것을 만든 Blender 스크립트 |

## 성능 표시

왼쪽 아래 FPS는 약 2초마다 갱신됩니다. 품질은 3/3에서 시작해, FPS가 연속으로 28 미만이면 한 단계씩 낮아지고 45 이상이 유지되면 다시 올라갑니다. 규칙은 `src/ui/quality.js`에 있습니다. 운영자 확인용 표시라 관측소 권한이 있는 계정에서만 보이며, 개발자 도구에서 `window.__iglooStats`로 FPS, 품질 단계, 삼각형 수, 드로 콜 수를 확인할 수 있습니다.
