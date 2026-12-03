# 복구

손실 유형에 맞는 절을 고릅니다. 스크립트는 storage 호스트에서 실행합니다.

| 상황 | 절차 | 소요 (스크립트 안내 기준) |
|---|---|---|
| 로컬 저장소는 정상, 데이터만 손실 | 1 → 4 → 5 | 30분~1시간 (63GB 기준) |
| 외장 HDD 고장 등으로 로컬 저장소 없음 | 2 → 1 → 4 → 5 | Glacier 대기 + 다운로드 1~2시간 |
| Docker 데이터(`/opt/data`) 복구 | 6 | - |

공통으로 `restic`이 필요합니다 (`sudo apt install restic`). 복원 대상 디스크에 최소 100GB 여유가 필요합니다.

## 1. 로컬 저장소에서 복원

```bash
./restic-restore-local.sh latest     # 스냅샷 ID를 주거나, 생략하면 대화형 선택
```

- 저장소 `/mnt/exthdd02/immich-archive-restic/restic`을 먼저 `check`합니다.
- 복원 위치는 `/mnt/exthdd02/restored-immich`입니다. 이미 있으면 `yes`를 입력해야 삭제 후 복원합니다.
- 전체 복원 또는 경로 패턴(예: `/mnt/exthdd02/minio/data/immich/library/*/2024/01/*`) 부분 복원을 고릅니다.
- **결과 경로: `/mnt/exthdd02/restored-immich/mnt/exthdd02/minio/data/immich`**
- 주의: 스크립트의 확인 경로와 마지막 안내는 `/mnt/minio/immich` 기준이라 실제와 다릅니다. 성공해도 "Expected path not found" 경고가 나올 수 있으니 위 결과 경로를 쓰세요.

## 2. S3 Glacier에서 받기

1. AWS CLI 자격증명을 `aws configure`로 설정하고, mc alias `aws`를 등록합니다. 자격증명은 git에 없습니다.
2. `./glacier-restore-request.sh [Bulk|Standard|Expedited] [1-30]`: 버킷의 모든 객체에 복원을 요청합니다. 생략하면 대화형으로 묻습니다. 복원 중인 객체는 건너뜁니다.

| Tier | 소요 | 비고 |
|---|---|---|
| Bulk | 5~12시간 | 기본값, 가장 저렴 |
| Standard | 3~5시간 | 긴급 |
| Expedited | 1~5분 | 객체당 250MB 제한, 실패할 수 있음 |

3. `./check-glacier-restore-status.sh`: 1시간마다 확인하고 끝나면 알립니다. 로그는 `~/.log/glacier-restore-status.log`입니다.
4. `./s3-to-local-download.sh [대상 경로]`: 기본 대상은 `/mnt/exthdd02/restored-restic-repo`입니다. 끝나면 저장소를 `check`합니다.
5. 받은 저장소로 복원합니다. 스크립트의 `RESTIC_REPO`는 고정값이라 직접 실행합니다.

```bash
restic -r /mnt/exthdd02/restored-restic-repo --insecure-no-password restore latest --target /mnt/exthdd02/restored-immich
```

## 3. 파일 검증

```bash
./verify-restore.sh /mnt/exthdd02/restored-immich/mnt/exthdd02/minio/data/immich [원본 경로]
```

- Immich 구조(`library`, `upload`, `thumbs`, `encoded-video`, `profile`)와 파일 수·용량을 확인합니다.
- 원본 경로를 주면 파일 수를 비교합니다. 사진 몇 장을 직접 열어 봅니다.

## 4. MinIO 데이터에 되돌리기

현재 구조는 다음과 같습니다 (확인됨, 2026-12-03 읽기 점검).

- `minio.service`가 root로 `/mnt/exthdd02/minio/data`를 서빙합니다.
- 데이터는 객체마다 `xl.meta`와 `part.1`을 둔 형식이고, 소유자는 전부 `root:root`입니다.
- album-vm의 rclone 원격 `immich-s3`(bucket `immich`)는 storage 호스트 LAN IP `192.168.1.15`의 MinIO를 봅니다. 포트는 storage `.env`의 `MINIO_PORT`입니다.

그래서 **MinIO가 떠 있는 동안 데이터 디렉터리에 직접 쓰지 않습니다.** 멈춘 상태에서 교체합니다.

1. album-vm: Immich 스택(server, ML, redis, postgres)을 Portainer에서 모두 중지합니다.
2. storage: `sudo systemctl stop minio.service`
3. 기존 `/mnt/exthdd02/minio/data/immich`를 `/mnt/exthdd02/minio/immich.before-restore`로 옮겨 보관합니다. data 디렉터리 밖으로 옮겨야 MinIO가 새 버킷으로 인식하지 않습니다.
4. 복원본을 제자리에 복사합니다: `sudo cp -a <결과 경로> /mnt/exthdd02/minio/data/immich`
   - 복원은 일반 사용자(restic, sudo 없음)로 하므로 복사본은 그 사용자 소유입니다. 그대로 두면 안 됩니다.
   - `sudo chown -R root:root /mnt/exthdd02/minio/data/immich`: 현재 데이터는 전부 root 소유이므로 MinIO를 시작하기 전에 맞춥니다. 기존 가이드의 `chown -R 1000:1000`은 틀렸습니다. MinIO는 root로 실행됩니다.
   - `sudo find /mnt/exthdd02/minio/data/immich ! -user root | head`가 비어 있는지 확인합니다.
5. `sudo systemctl start minio.service`, 그다음 `systemctl is-active minio.service`와 `journalctl -u minio.service -n 50 --no-pager`에서 에러가 없는지 봅니다.
6. album-vm: rclone 마운트가 옛 캐시를 들고 있을 수 있으니 `/etc/local.d/rclone.start`를 다시 실행하거나 재부팅합니다. 캐시 갱신이 필요한지는 미검증입니다.
7. Immich 서버와 ML 컨테이너는 아직 켜지 않습니다. [5](#5-immich-db-복구-파일과-맞추기)의 DB 복구가 끝난 뒤에 시작합니다.

**일부 파일만 되돌릴 때**도 데이터 디렉터리에 직접 복사하지 않습니다. MinIO가 떠 있는 상태에서 S3 API로 넣습니다 (`mc cp`). mc alias 설정은 미검증입니다.

## 5. Immich DB 복구 (파일과 맞추기)

DB 백업은 두 가지입니다.

| 출처 | 내용 | 주기 | 비고 |
|---|---|---|---|
| 월간 파일 스냅샷 안의 `backups/` | Immich가 만든 논리 덤프 `immich-db-backup-*.sql.gz` (immich 버킷 안, 확인됨) | 월 1회 (restic) | 파일과 같은 스냅샷에서 나옴 |
| `/opt/data/immich-db` 원본 파일 | Postgres 데이터 디렉터리 raw 복사본 | 매일 04:00 (docker-volume) | DB가 실행 중에 복사되므로 일관성 보장 없음 (미검증) |

**맞추는 법:** 파일을 복원한 것과 같은 스냅샷의 `backups/` 덤프를 씁니다. 파일과 DB가 같은 시점에서 나옵니다. 덤프는 스냅샷 시점 직전의 것이라 그 뒤에 올라간 사진은 DB에 없을 수 있습니다. raw 복사본은 파일 복원 시점과 날짜가 다를 수 있어 누락 파일이나 고아 파일이 생길 수 있으니 최후 수단입니다.

**논리 덤프 복구 (기본):**

1. §1 또는 §2로 복원하면 `<결과 경로>/backups/` 아래에 덤프가 같이 나옵니다. 가장 최신 것을 고릅니다.
2. Immich 스택은 §4에서 중지된 상태입니다. Portainer에서 `immich_postgres`만 시작합니다.
3. DB에 덤프를 넣습니다. DB 이름, 사용자, 비밀번호는 Portainer 스택 Env의 `DB_DATABASE_NAME`, `DB_USERNAME`, `DB_PASSWORD` 값을 씁니다. 정확한 명령(압축 해제, 파이프, search_path 처리)은 Immich 공식 복원 문서를 따릅니다. 이 저장소에서는 미검증입니다.
4. `immich_server`와 `immich_machine_learning`을 시작하고 마이그레이션 로그에 에러가 없는지 봅니다. Immich 서버는 이 단계에서 처음 켭니다.

**raw 복사본 복구 (최후 수단, 미검증):**

1. §6으로 `<임시 경로>/mnt/exthdd02/backup-docker/album-vm/immich-db/`를 꺼냅니다.
2. Immich 스택은 §4에서 이미 중지된 상태입니다.
3. 기존 `/opt/data/immich-db`는 이름을 바꿔 보관하고, 복원본을 넣습니다. 소유자는 기존 디렉터리와 같게 맞춥니다 (확인됨: uid 999, 권한 700).
4. 스택을 시작하고 [7](#7-복구-후-점검)을 봅니다.

## 6. Docker 데이터 복구 (`/opt/data`)

```bash
restic -r /mnt/exthdd02/docker-volume-restic/restic --insecure-no-password snapshots --tag docker-volume
restic -r /mnt/exthdd02/docker-volume-restic/restic --insecure-no-password restore <snapshot-id> --target <임시 경로>
```

- 결과는 `<임시 경로>/mnt/exthdd02/backup-docker/<vm>/`입니다. 최신본만 필요하면 rsync 미러 `/mnt/exthdd02/backup-docker/<vm>/`을 씁니다.
- 대상 VM의 스택을 Portainer에서 중지한 뒤 복사하고 다시 시작합니다.
- service-vm의 `/opt/data/portainer`(Portainer 데이터)와 `/opt/data/tailscale`(root 전용 700, 노드 상태)도 같은 방식으로 복구합니다. 복구 후 Tailscale 상태는 [service-vm README](https://github.com/saintkim12/onyu-home-service-vm#tailscale)에서 확인합니다.

## 7. 복구 후 점검

- `immich_server` 헬스가 정상이고 로그에 DB 에러가 없습니다.
- 웹에서 사진 수와 최근 사진을 확인하고, 사진 몇 장을 열어 봅니다.
- 누락 파일: Immich의 점검 기능으로 확인합니다 (메뉴명 미검증).
- album-vm에서 `/mnt/immich-s3`가 보이고 파일 목록을 읽을 수 있습니다.
- storage: `systemctl is-active minio.service`가 active이고 journal에 에러가 없습니다.

## 8. 복원 테스트 (분기별, 수동)

`test-restore-quarterly.sh`는 저장소 `check`, 스냅샷 목록, 샘플 부분 복원을 확인합니다. 로그는 `~/.log/test-restore-quarterly.log`입니다.

## 알려진 문제

- `restic-restore-local.sh`와 `verify-restore.sh`의 기본 경로(`/mnt/minio/immich`)가 실제 스냅샷 경로와 다릅니다. 이 문서의 경로를 쓰세요.
- 저장소를 `--insecure-no-password`로 만들었습니다. 저장소 접근 권한이 곧 데이터 접근 권한입니다.
- Immich 논리 덤프 복구 명령과 raw DB 일관성은 이 저장소에서 검증하지 않았습니다.
