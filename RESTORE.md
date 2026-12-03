# 복구

손실 유형에 맞는 절을 고릅니다. 스크립트는 storage 호스트에서 실행합니다.

| 상황 | 절차 | 소요 (스크립트 안내 기준) |
|---|---|---|
| 로컬 저장소는 정상, 데이터만 손실 | 1 | 30분~1시간 (63GB 기준) |
| 외장 HDD 고장 등으로 로컬 저장소 없음 | 2 → 1 | Glacier 대기 + 다운로드 1~2시간 |
| Docker 데이터(`/opt/data`) 복구 | 5 | - |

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

이후 1절의 결과 경로와 3절 검증을 따릅니다.

## 3. 검증

```bash
./verify-restore.sh /mnt/exthdd02/restored-immich/mnt/exthdd02/minio/data/immich [원본 경로]
```

- Immich 구조(`library`, `upload`, `thumbs`, `encoded-video`, `profile`)와 파일 수·용량을 확인합니다.
- 원본 경로를 주면 파일 수를 비교합니다.
- 사진 몇 장을 직접 열어 확인합니다.

## 4. Immich에 적용

1. Immich 스택을 Portainer에서 중지합니다.
2. 기존 데이터 `/mnt/exthdd02/minio/data/immich`는 이름을 바꿔 보관합니다.
3. 복원본을 `/mnt/exthdd02/minio/data/immich`로 옮깁니다.
4. 소유자를 맞춥니다. 기존 가이드는 `chown -R 1000:1000`을 안내했습니다. 적용 전에 실제 소유자를 확인하세요.
5. Immich 스택을 시작하고 웹에서 확인합니다.

## 5. Docker 데이터 복구 (`/opt/data`)

```bash
restic -r /mnt/exthdd02/docker-volume-restic/restic --insecure-no-password snapshots --tag docker-volume
restic -r /mnt/exthdd02/docker-volume-restic/restic --insecure-no-password restore <snapshot-id> --target <임시 경로>
```

- 결과는 `<임시 경로>/mnt/exthdd02/backup-docker/<vm>/`입니다.
- 최신본만 필요하면 rsync 미러 `/mnt/exthdd02/backup-docker/<vm>/`을 씁니다.
- 대상 VM의 스택을 Portainer에서 중지한 뒤 복사하고 다시 시작합니다.

## 6. 복원 테스트 (분기별, 수동)

`test-restore-quarterly.sh`는 저장소 `check`, 스냅샷 목록, 샘플 부분 복원을 확인합니다. 로그는 `~/.log/test-restore-quarterly.log`입니다.

## 알려진 문제

- `restic-restore-local.sh`와 `verify-restore.sh`의 기본 경로(`/mnt/minio/immich`)가 실제 스냅샷 경로와 다릅니다. 이 문서의 경로를 쓰세요.
- 저장소를 `--insecure-no-password`로 만들었습니다. 저장소 접근 권한이 곧 데이터 접근 권한입니다.
